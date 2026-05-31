{ lib }:

# Typed schema for st's config.def.h.
#
# Internal symbol (`_` prefix). Consume via `nix/lib.nix` → `schema`.
#
# Each entry pairs a Nix-side option type (for `lib.mkOption`) with a C-side
# emitter (for `_mkConfigDefH.nix`). The order in the `schema` list determines
# the order of declarations in the generated `config.def.h`.
#
# This file mirrors siduck/st's upstream `config.def.h` as of this commit.
# Defaults reproduce that file's behavior; user overrides flow through the
# `programs.st-snazzy.config.*` module options (NixOS + home-manager) or the
# `pkgs.st-snazzy.override { config = { ... }; }` package argument.
#
# What's typed here:
#   - Every scalar global (~40 options)
#   - The 260-entry color palette (structured: ansi/bright/extended/cursor/...)
#
# What lives in `extraConfig` instead, and why — see `defaultExtraConfig`
# below. tl;dr: anything referencing X11 keysym macros, X11 modifier masks,
# or function pointers to symbols defined in st.c/x.c (i.e. the
# shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] arrays) is fork-specific
# and would couple this schema to a single fork's symbol table. Typing it
# would also require shipping ~200-row lookup tables for X11 constants that
# nixpkgs would have to keep in sync with X11 headers. A future PR may
# introduce a "curated shortcuts" typed surface for the 90%-case bindings
# (copy/paste/zoom/scroll/newterm/transparency); for now those live as
# editable C lines inside the default extraConfig block.

let
  # ─── C emitters ────────────────────────────────────────────────────────
  # `"` is escaped to `\"` so users can embed double quotes safely.
  # Backslashes pass through unchanged so C escape sequences like `\033`
  # work the way users expect when copy-pasting from suckless docs.
  escapeCQuote = lib.replaceStrings [ ''"'' ] [ ''\"'' ];

  cString = s: ''"${escapeCQuote s}"'';
  cWString = s: ''L"${escapeCQuote s}"'';
  cNullableString = s: if s == null then "NULL" else cString s;
  cExpr = s: s;
  cInt = n: toString n;
  cBool = b: if b then "1" else "0";
  # Strip trailing zeros from Nix's `toString` of a float (which gives 6
  # decimal places) so output matches the hand-written style: 1.0 not
  # 1.000000, 0.05 not 0.050000. Keeps at least one digit after the dot.
  trimTrailingZeros = s:
    if lib.hasSuffix "0" s && !lib.hasSuffix ".0" s
    then trimTrailingZeros (lib.removeSuffix "0" s)
    else s;
  # If the input is an integer-valued Nix number we emit it without the `.0`
  # suffix — `double x = 8;` is valid C and matches the upstream style of
  # `static double minlatency = 8;`.
  cFloat = f:
    let s = toString f;
    in if lib.hasInfix "." s then trimTrailingZeros s else s;
  cStringList = xs:
    "{ " + lib.concatStringsSep ", " (map cString xs) + " }";

  # ─── Color palette ─────────────────────────────────────────────────────
  ansiOrder = [ "black" "red" "green" "yellow" "blue" "magenta" "cyan" "white" ];

  # Default palette: Gruvbox (matches siduck/st upstream config.def.h).
  defaultColors = {
    ansi = {
      black = "#282828"; red = "#cc241d"; green = "#98971a"; yellow = "#d79921";
      blue = "#458588"; magenta = "#b16286"; cyan = "#689d6a"; white = "#a89984";
    };
    bright = {
      black = "#928374"; red = "#fb4934"; green = "#b8bb26"; yellow = "#fabd2f";
      blue = "#83a598"; magenta = "#d3869b"; cyan = "#8ec07c"; white = "#ebdbb2";
    };
    extended = [ ];  # color slots 16..254 (sparse, default empty)
    cursor = "#add8e6";
    reverseCursor = "#555555";
    background = "#282828";
    foreground = "#ffffff";
  };

  renderColorsBlock = colors:
    let
      ansiRows = map (k:
        ''  "${colors.ansi.${k}}", /* ${k} */''
      ) ansiOrder;
      brightRows = map (k:
        ''  "${colors.bright.${k}}", /* bright ${k} */''
      ) ansiOrder;
      extendedRows = lib.imap0 (i: c:
        ''  [${toString (16 + i)}] = "${c}",''
      ) colors.extended;
      tailRows = [
        ''  [255] = 0,''
        ''  "${colors.cursor}",        /* 256 -> cursor */''
        ''  "${colors.reverseCursor}", /* 257 -> rev cursor */''
        ''  "${colors.background}",    /* 258 -> bg */''
        ''  "${colors.foreground}",    /* 259 -> fg */''
      ];
    in lib.concatStringsSep "\n" ([
      "/* Terminal colors (16 first used in escape sequence) */"
      "static const char *colorname[] = {"
    ] ++ ansiRows ++ brightRows ++ extendedRows ++ tailRows ++ [ "};" ]);

  # ─── Color xresources: 16 ANSI + bg/fg/cursor (mirrors upstream) ──────
  colorXresources =
    let
      ansiXr = lib.imap0 (i: _k: {
        name = "color${toString i}";
        xtype = "STRING";
        addrOf = "&colorname[${toString i}]";
      }) ansiOrder;
      brightXr = lib.imap0 (i: _k: {
        name = "color${toString (8 + i)}";
        xtype = "STRING";
        addrOf = "&colorname[${toString (8 + i)}]";
      }) ansiOrder;
    in ansiXr ++ brightXr ++ [
      { name = "background";  xtype = "STRING"; addrOf = "&colorname[258]"; }
      { name = "foreground";  xtype = "STRING"; addrOf = "&colorname[259]"; }
      { name = "cursorColor"; xtype = "STRING"; addrOf = "&colorname[256]"; }
    ];

  # ─── Type aliases for option specs ────────────────────────────────────
  # `colorsType` mirrors the structured colors attrset shape.
  colorsType = lib.types.submodule {
    options = {
      ansi = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs ansiOrder (_: lib.mkOption {
            type = lib.types.str;
            description = "Hex color, e.g. \"#cc241d\".";
          });
        };
        description = "ANSI colors 0–7 (palette slots 0..7).";
      };
      bright = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs ansiOrder (_: lib.mkOption {
            type = lib.types.str;
            description = "Hex color for the bright ANSI slot.";
          });
        };
        description = "Bright ANSI colors 8–15 (palette slots 8..15).";
      };
      extended = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Optional palette slots 16..254 (sparse; first entry becomes [16],
          second [16+1], etc.). Slot [255] is reserved as a NULL sentinel.
        '';
      };
      cursor = lib.mkOption { type = lib.types.str; description = "Cursor color (palette slot 256)."; };
      reverseCursor = lib.mkOption { type = lib.types.str; description = "Reverse cursor color (palette slot 257)."; };
      background = lib.mkOption { type = lib.types.str; description = "Default background (palette slot 258)."; };
      foreground = lib.mkOption { type = lib.types.str; description = "Default foreground (palette slot 259)."; };
    };
  };

in
{
  inherit defaultColors;

  # Re-export emitters so external tooling (tests, future schemas) can reuse them.
  emitters = {
    inherit cString cWString cNullableString cExpr cInt cBool cFloat cStringList;
  };

  schema = [
    {
      name = "font";
      storage = "static";
      cType = "char *";
      cIdentifier = "font";
      emit = cString;
      default = "JetBrainsMono Nerd Font :pixelsize=15:antialias=true:autohint=true";
      type = lib.types.str;
      description = ''
        Primary fontconfig font string. See
        http://freedesktop.org/software/fontconfig/fontconfig-user.html
      '';
      leadingComment = ''
        /*
         * appearance
         *
         * font: see http://freedesktop.org/software/fontconfig/fontconfig-user.html
         */'';
      xresource = { name = "font"; xtype = "STRING"; };
    }

    {
      name = "font2";
      storage = "static";
      cType = "char *";
      cIdentifier = "font2";
      arrayLen = "[]";
      emit = list:
        "{ " + lib.concatStringsSep ", " (map cString list) + " }";
      default = [ "JetBrainsMono Nerd Font :pixelsize=15:antialias=true:autohint=true" ];
      type = lib.types.listOf lib.types.str;
      description = ''
        Fallback fonts tried when the primary font lacks a glyph.
      '';
      xresources = [ { name = "fontalt0"; xtype = "STRING"; addrOf = "&font2[0]"; } ];
    }

    {
      name = "borderpx";
      storage = "static";
      cType = "int";
      cIdentifier = "borderpx";
      emit = cInt;
      default = 0;
      type = lib.types.int;
      description = "Padding (in pixels) between the terminal cells and the window border.";
      xresource = { name = "borderpx"; xtype = "INTEGER"; };
    }

    {
      name = "shell";
      storage = "static";
      cType = "char *";
      cIdentifier = "shell";
      emit = cString;
      default = "/bin/sh";
      type = lib.types.str;
      description = ''
        Shell to exec. Precedence at runtime is:
          1. program passed with -e
          2. utmp option
          3. SHELL environment variable
          4. value of shell in /etc/passwd
          5. this value
      '';
      leadingComment = ''
        /*
         * What program is execed by st depends of these precedence rules:
         * 1: program passed with -e
         * 2: utmp option
         * 3: SHELL environment variable
         * 4: value of shell in /etc/passwd
         * 5: value of shell in config.h
         */'';
      xresource = { name = "shell"; xtype = "STRING"; };
    }

    {
      name = "utmp";
      storage = "";
      cType = "char *";
      cIdentifier = "utmp";
      emit = cNullableString;
      default = null;
      type = lib.types.nullOr lib.types.str;
      description = "utmp argument; null emits NULL.";
    }

    {
      name = "stty_args";
      storage = "";
      cType = "char *";
      cIdentifier = "stty_args";
      emit = cString;
      default = "stty raw pass8 nl -echo -iexten -cstopb 38400";
      type = lib.types.str;
      description = "Arguments passed to stty(1) for the slave PTY.";
    }

    {
      name = "vtiden";
      storage = "";
      cType = "char *";
      cIdentifier = "vtiden";
      emit = cString;
      default = "\\033[?6c";
      type = lib.types.str;
      description = "Identification sequence returned for DA and DECID.";
      leadingComment = ''/* identification sequence returned in DA and DECID */'';
    }

    {
      name = "cwscale";
      storage = "static";
      cType = "float";
      cIdentifier = "cwscale";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Character cell *width* multiplier (kerning).";
      leadingComment = ''/* Kerning / character bounding-box multipliers */'';
      xresource = { name = "cwscale"; xtype = "FLOAT"; };
    }

    {
      name = "chscale";
      storage = "static";
      cType = "float";
      cIdentifier = "chscale";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Character cell *height* multiplier (line spacing).";
      xresource = { name = "chscale"; xtype = "FLOAT"; };
    }

    {
      name = "worddelimiters";
      storage = "";
      cType = "wchar_t *";
      cIdentifier = "worddelimiters";
      emit = cWString;
      default = " ";
      type = lib.types.str;
      description = ''
        Characters that delimit words for selection (double-click). The
        suckless docs suggest values like " `'\"()[]{}".
      '';
      leadingComment = ''
        /*
         * word delimiter string
         *
         * More advanced example: L" `'\"()[]{}"
         */'';
    }

    {
      name = "doubleclicktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "doubleclicktimeout";
      emit = cInt;
      default = 300;
      type = lib.types.ints.unsigned;
      description = "Double-click selection window, in milliseconds.";
      leadingComment = ''/* selection timeouts (in milliseconds) */'';
    }

    {
      name = "tripleclicktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "tripleclicktimeout";
      emit = cInt;
      default = 600;
      type = lib.types.ints.unsigned;
      description = "Triple-click selection window, in milliseconds.";
    }

    {
      name = "allowaltscreen";
      storage = "";
      cType = "int";
      cIdentifier = "allowaltscreen";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "Enable the alternate screen buffer (1) or not (0).";
      leadingComment = ''/* alt screens */'';
    }

    {
      name = "minlatency";
      storage = "static";
      cType = "double";
      cIdentifier = "minlatency";
      emit = cFloat;
      default = 8;
      type = lib.types.either lib.types.int lib.types.float;
      description = ''
        Minimum draw latency (ms). Within [minlatency, maxlatency] st waits
        for content to settle before drawing to avoid partial draws. Low
        values flicker more.
      '';
      leadingComment = ''
        /*
         * draw latency range in ms - from new content/keypress/etc until drawing.
         * within this range, st draws when content stops arriving (idle). mostly it's
         * near minlatency, but it waits longer for slow updates to avoid partial draw.
         * low minlatency will tear/flicker more, as it can "detect" idle too early.
         */'';
    }

    {
      name = "maxlatency";
      storage = "static";
      cType = "double";
      cIdentifier = "maxlatency";
      emit = cFloat;
      default = 33;
      type = lib.types.either lib.types.int lib.types.float;
      description = "Maximum draw latency (ms). See minlatency.";
    }

    {
      name = "su_timeout";
      storage = "static";
      cType = "uint";
      cIdentifier = "su_timeout";
      emit = cInt;
      default = 200;
      type = lib.types.ints.unsigned;
      description = ''
        Synchronized-Update timeout (ms).
        https://gitlab.com/gnachman/iterm2/-/wikis/synchronized-updates-spec
      '';
      leadingComment = ''
        /*
         * Synchronized-Update timeout in ms
         * https://gitlab.com/gnachman/iterm2/-/wikis/synchronized-updates-spec
         */'';
    }

    {
      name = "blinktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "blinktimeout";
      emit = cInt;
      default = 800;
      type = lib.types.ints.unsigned;
      description = ''
        Cursor blink interval (ms). Set 0 to disable blinking.
      '';
      leadingComment = ''
        /*
         * blinking timeout (set to 0 to disable blinking) for the terminal blinking
         * attribute.
         */'';
      xresource = { name = "blinktimeout"; xtype = "INTEGER"; };
    }

    {
      name = "ximspot_update_interval";
      storage = "";
      cType = "int";
      cIdentifier = "ximspot_update_interval";
      emit = cInt;
      default = 1000;
      type = lib.types.int;
      description = ''
        XIM spot update interval (ms). Improves performance for XIM users
        without disabling the feature.
      '';
      leadingComment = ''
        /*
         * interval (in milliseconds) between each successive call to ximspot. This
         * improves terminal performance while not reducing functionality to those
         * whom need XIM support.
         */'';
      xresource = { name = "ximspot_update_interval"; xtype = "INTEGER"; };
    }

    {
      name = "cursorthickness";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cursorthickness";
      emit = cInt;
      default = 2;
      type = lib.types.ints.unsigned;
      description = "Thickness (px) of underline and bar cursors.";
      leadingComment = ''/* thickness of underline and bar cursors */'';
    }

    {
      name = "boxdraw";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = ''
        1: render most line/block characters without using the font for
        perfect cell alignment (U2500–U259F except dashes/diagonals). Bold
        affects line thickness if boxdraw_bold is non-zero. Italic is ignored.
        0: render all U25XX glyphs normally from the font.
      '';
      leadingComment = ''
        /*
         * 1: render most of the lines/blocks characters without using the font for
         *    perfect alignment between cells (U2500 - U259F except dashes/diagonals).
         *    Bold affects lines thickness if boxdraw_bold is not 0. Italic is ignored.
         * 0: disable (render all U25XX glyphs normally from the font).
         */'';
    }

    {
      name = "boxdraw_bold";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw_bold";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "If 1, bold attribute thickens boxdraw lines.";
    }

    {
      name = "boxdraw_braille";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw_braille";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "Braille block (U28XX): 1 → render as adjacent pixels, 0 → use font.";
      leadingComment = ''/* braille (U28XX):  1: render as adjacent "pixels",  0: use font */'';
    }

    {
      name = "bellvolume";
      storage = "static";
      cType = "int";
      cIdentifier = "bellvolume";
      emit = cInt;
      default = 0;
      type = lib.types.ints.between (-100) 100;
      description = ''
        Bell volume in the range [-100, 100]. 0 disables the bell.
      '';
      leadingComment = ''
        /*
         * bell volume. It must be a value between -100 and 100. Use 0 for disabling
         * it
         */'';
      xresource = { name = "bellvolume"; xtype = "INTEGER"; };
    }

    {
      name = "termname";
      storage = "";
      cType = "char *";
      cIdentifier = "termname";
      emit = cString;
      default = "st-256color";
      type = lib.types.str;
      description = "Value advertised in the TERM environment variable.";
      leadingComment = ''/* default TERM value */'';
      xresource = { name = "termname"; xtype = "STRING"; };
    }

    {
      name = "tabspaces";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "tabspaces";
      emit = cInt;
      default = 8;
      type = lib.types.ints.unsigned;
      description = ''
        Spaces per tab. If you change this, also update the »it« value in
        st.info and reinstall the terminfo entry, and run `stty tabs` to
        prevent kernel-level tab expansion.
      '';
      leadingComment = ''
        /*
         * spaces per tab
         *
         * When you are changing this value, don't forget to adapt the »it« value in
         * the st.info and appropriately install the st.info in the environment where
         * you use this st version.
         *
         *	it#$tabspaces,
         *
         * Secondly make sure your kernel is not expanding tabs. When running `stty
         * -a` »tab0« should appear. You can tell the terminal to not expand tabs by
         *  running following command:
         *
         *	stty tabs
         */'';
      xresource = { name = "tabspaces"; xtype = "INTEGER"; };
    }

    {
      name = "alpha";
      storage = "";
      cType = "float";
      cIdentifier = "alpha";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Background opacity (0.0 = fully transparent, 1.0 = opaque).";
      leadingComment = ''/* bg opacity */'';
      xresource = { name = "alpha"; xtype = "FLOAT"; };
    }

    # ─── Color palette (standalone) ───────────────────────────────────
    {
      name = "colors";
      standalone = true;
      cIdentifier = "colorname";  # purely informational; not used by renderer
      render = renderColorsBlock;
      default = defaultColors;
      type = colorsType;
      description = ''
        260-element terminal color palette (Gruvbox by default).
        Slots 0..7 = ANSI, 8..15 = bright ANSI, 16..254 = extended (sparse),
        255 = NULL sentinel, 256 = cursor, 257 = reverse cursor,
        258 = background, 259 = foreground.
      '';
      xresources = colorXresources;
    }

    {
      name = "defaultfg";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultfg";
      emit = cInt;
      default = 259;
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default foreground.";
      leadingComment = ''
        /*
         * Default colors (colorname index)
         * foreground, background, cursor, reverse cursor
         */'';
    }

    {
      name = "defaultbg";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultbg";
      emit = cInt;
      default = 258;
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default background.";
    }

    {
      name = "defaultcs";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultcs";
      emit = cInt;
      default = 256;
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default cursor color.";
    }

    {
      name = "defaultrcs";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultrcs";
      emit = cInt;
      default = 257;
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default reverse cursor color.";
    }

    {
      name = "cursorshape";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cursorshape";
      emit = cInt;
      default = 1;
      type = lib.types.ints.between 0 8;
      description = ''
        Cursor shape:
          0/1 = Blinking block (default)
          2   = Steady block
          3   = Blinking underline
          4   = Steady underline
          5   = Blinking bar
          6   = Steady bar
          7   = Blinking st cursor
          8   = Steady st cursor
        Reference: CSI Ps SP q at
        https://invisible-island.net/xterm/ctlseqs/ctlseqs.html
      '';
      leadingComment = ''
        /*
         * https://invisible-island.net/xterm/ctlseqs/ctlseqs.html#h4-Functions-using-CSI-_-ordered-by-the-final-character-lparen-s-rparen:CSI-Ps-SP-q.1D81
         * Default style of cursor
         * 0: Blinking block
         * 1: Blinking block (default)
         * 2: Steady block ("█")
         * 3: Blinking underline
         * 4: Steady underline ("_")
         * 5: Blinking bar
         * 6: Steady bar ("|")
         * 7: Blinking st cursor
         * 8: Steady st cursor
         */'';
    }

    {
      name = "cols";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cols";
      emit = cInt;
      default = 80;
      type = lib.types.ints.unsigned;
      description = "Initial terminal width (columns).";
      leadingComment = ''/* Default columns and rows numbers */'';
    }

    {
      name = "rows";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "rows";
      emit = cInt;
      default = 24;
      type = lib.types.ints.unsigned;
      description = "Initial terminal height (rows).";
    }

    {
      name = "mouseshape";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mouseshape";
      emit = cExpr;
      default = "XC_xterm";
      type = lib.types.str;
      description = ''
        Mouse cursor shape. Value is a C identifier from
        <X11/cursorfont.h>, e.g. "XC_xterm", "XC_arrow", "XC_left_ptr".
        Emitted verbatim into config.def.h.
      '';
      leadingComment = ''/* Default colour and shape of the mouse cursor */'';
    }

    {
      name = "mousefg";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mousefg";
      emit = cInt;
      default = 7;
      type = lib.types.ints.unsigned;
      description = "colorname index for mouse cursor foreground.";
    }

    {
      name = "mousebg";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mousebg";
      emit = cInt;
      default = 0;
      type = lib.types.ints.unsigned;
      description = "colorname index for mouse cursor background.";
    }

    {
      name = "defaultattr";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "defaultattr";
      emit = cInt;
      default = 11;
      type = lib.types.ints.unsigned;
      description = ''
        colorname index used to display font-attribute fallback indicator
        when fontconfig picked a font that doesn't match the request.
      '';
      leadingComment = ''
        /*
         * Color used to display font attributes when fontconfig selected a font which
         * doesn't match the ones requested.
         */'';
    }

    {
      name = "ignoremod";
      storage = "static";
      cType = "uint";
      cIdentifier = "ignoremod";
      emit = cExpr;
      default = "Mod2Mask|XK_SWITCH_MOD";
      type = lib.types.str;
      description = ''
        Modifier mask of X11 state bits to ignore when matching key/button
        events. Value is a verbatim C expression of X11 mod constants
        (e.g. "Mod2Mask|XK_SWITCH_MOD"). By default ignores numlock and
        keyboard layout switching.
      '';
      leadingComment = ''
        /*
         * State bits to ignore when matching key or button events.  By default,
         * numlock (Mod2Mask) and keyboard layout (XK_SWITCH_MOD) are ignored.
         */'';
    }

    {
      name = "forceselmod";
      storage = "static";
      cType = "uint";
      cIdentifier = "forceselmod";
      emit = cExpr;
      default = "ShiftMask";
      type = lib.types.str;
      description = ''
        Modifier that overrides mouse-select when MODE_MOUSE is set.
        Verbatim C expression. Set 0 to disable.
      '';
      leadingComment = ''
        /*
         * Override mouse-select while mask is active (when MODE_MOUSE is set).
         * Note that if you want to use ShiftMask with selmasks, set this to an other
         * modifier, set to 0 to not use it.
         */'';
    }
  ];

  # ─── extraConfig: things that resist typing without forcing this module ─
  #   to track one fork's symbol table.
  #
  # This is the *default* extraConfig — it ships the same arrays the
  # hand-written config.def.h ships, so the build behaves identically to
  # the upstream source out of the box. Users override `extraConfig` to
  # replace this block wholesale.
  #
  # What's here and why:
  #
  #   mousescrollincrement
  #     Could be typed, but it's only meaningful as input to mkeys[] below;
  #     keeping them together is clearer.
  #
  #   mshortcuts[]
  #     Uses Button4/Button5 (X11 button constants) and XK_NO_MOD
  #     (preprocessor token from <X11/keysym.h>). Typing the masks would
  #     require shipping an X11 lookup table that nixpkgs has to keep in
  #     sync with X11 headers.
  #
  #   MODKEY / TERMMOD #defines
  #     Preprocessor macros that the shortcuts[] table references. Must
  #     appear verbatim before that table.
  #
  #   mkeys[]
  #     Same shape as mshortcuts[] but with function pointers (kscrollup,
  #     kscrolldown, zoom). The function set is *fork-specific* — vanilla
  #     suckless st doesn't have all of these; siduck/st patches add more.
  #     Typing this couples the schema to one fork's symbol table.
  #
  #   openurlcmd[] / copyurlcmd[] / copyoutput[]
  #     argv arrays passed to externalpipe. Could be typed as `list str`,
  #     but they're only meaningful as arguments to specific shortcuts[]
  #     entries below — typing them in isolation would feel disconnected.
  #
  #   shortcuts[]
  #     The main keybinding table. Each row is {mask, KeySym, void(*)(Arg*), Arg}.
  #     Same reason as mkeys[]: fork-specific function set + X11 keysym
  #     macros. A *curated* typed surface for the 90% case (copy/paste/zoom/
  #     scroll/newterm/transparency) is planned for a follow-up PR.
  #
  #   mappedkeys[]
  #     Sentinel { -1 } by default — an array of additional KeySym values
  #     to capture beyond X11 function keys. Empty case isn't worth typing.
  #
  #   key[]
  #     ~211-entry compatibility table mapping every keysym+modifier
  #     combination to its terminfo-flavored escape sequence. This is
  #     essentially terminfo-as-C. Typing it would mean shipping a
  #     200-row lookup nixpkgs has to keep in sync with X11 headers, for
  #     near-zero user benefit.
  #
  #   selmasks[]
  #     One-entry sparse array indexed by SEL_RECTANGULAR (a C enum).
  #     Designated-initializer + enum index doesn't map cleanly to Nix.
  #
  #   ascii_printable[]
  #     A static lookup table of printable ASCII used for advance-width
  #     estimation. Not user-configurable in practice.
  defaultExtraConfig = ''
    /*
     * Internal mouse shortcuts.
     * Beware that overloading Button1 will disable the selection.
     */
    const unsigned int mousescrollincrement = 3;
    static MouseShortcut mshortcuts[] = {
      /* button               mask            string */
      { Button4,              XK_NO_MOD,      "\031" },
      { Button5,              XK_NO_MOD,      "\005" },
    };

    /* Internal keyboard shortcuts. */
    #define MODKEY Mod1Mask
    #define TERMMOD (Mod4Mask|ShiftMask)

    MouseKey mkeys[] = {
      /* button               mask            function        argument */
      { Button4,              XK_NO_MOD,      kscrollup,      {.i =  mousescrollincrement} },
      { Button5,              XK_NO_MOD,      kscrolldown,    {.i =  mousescrollincrement} },
      { Button4,              Mod4Mask,        zoom,           {.f =  +1} },
      { Button5,              Mod4Mask,        zoom,           {.f =  -1} },
    };

    static char *openurlcmd[] = { "/bin/sh", "-c", "st-urlhandler", "externalpipe", NULL };

    static char *copyurlcmd[] = { "/bin/sh", "-c",
      "tmp=$(sed 's/.*│//g' | tr -d '\n' | grep -aEo '(((http|https|gopher|gemini|ftp|ftps|git)://|www\\.)[a-zA-Z0-9.]*[:]?[a-zA-Z0-9./@$&%?$#=_-~]*)|((magnet:\\?xt=urn:btih:)[a-zA-Z0-9]*)' | uniq | sed 's/^www./http:\\/\\/www\\./g' ); IFS=; [ ! -z $tmp ] && echo $tmp | dmenu -i -p 'Copy which url?' -l 10 | tr -d '\n' | xclip -selection clipboard",
      "externalpipe", NULL };

    static char *copyoutput[] = { "/bin/sh", "-c", "st-copyout", "externalpipe", NULL };

    static Shortcut shortcuts[] = {
      /* mask                 keysym          function        argument */
      { XK_ANY_MOD,           XK_Break,       sendbreak,      {.i =  0} },
      { ControlMask,          XK_Print,       toggleprinter,  {.i =  0} },
      { ShiftMask,            XK_Print,       printscreen,    {.i =  0} },
      { XK_ANY_MOD,           XK_Print,       printsel,       {.i =  0} },
      { MODKEY,               XK_comma,       zoom,           {.f = +1} },
      { MODKEY,               XK_period,      zoom,           {.f = -1} },
      { MODKEY,               XK_g,           zoomreset,      {.f =  0} },
      { ControlMask|ShiftMask,XK_C,           clipcopy,       {.i =  0} },
      { ShiftMask,            XK_Insert,      clippaste,      {.i =  0} },
      { ControlMask|ShiftMask,XK_V,           clippaste,      {.i =  0} },
      { XK_ANY_MOD,           Button2,        selpaste,       {.i =  0} },
      { MODKEY,               XK_Num_Lock,    numlock,        {.i =  0} },
      { ControlMask|ShiftMask,XK_U,           iso14755,       {.i =  0} },
      { ShiftMask,            XK_Page_Up,     kscrollup,      {.i = -1} },
      { ShiftMask,            XK_Page_Down,   kscrolldown,    {.i = -1} },
      { MODKEY,               XK_Page_Up,     kscrollup,      {.i = -1} },
      { MODKEY,               XK_Page_Down,   kscrolldown,    {.i = -1} },
      { MODKEY,               XK_k,           kscrollup,      {.i =  1} },
      { MODKEY,               XK_j,           kscrolldown,    {.i =  1} },
      { MODKEY,               XK_Up,          kscrollup,      {.i =  1} },
      { MODKEY,               XK_Down,        kscrolldown,    {.i =  1} },
      { MODKEY,               XK_u,           kscrollup,      {.i = -1} },
      { MODKEY,               XK_d,           kscrolldown,    {.i = -1} },
      { MODKEY,               XK_s,           changealpha,    {.f = -0.05} },
      { MODKEY,               XK_a,           changealpha,    {.f = +0.05} },
      { MODKEY,               XK_m,           changealpha,    {.f = +2.00} },
      { TERMMOD,              XK_Up,          zoom,           {.f = +1} },
      { TERMMOD,              XK_Down,        zoom,           {.f = -1} },
      { TERMMOD,              XK_K,           zoom,           {.f = +1} },
      { TERMMOD,              XK_J,           zoom,           {.f = -1} },
      { TERMMOD,              XK_U,           zoom,           {.f = +2} },
      { TERMMOD,              XK_D,           zoom,           {.f = -2} },
      { MODKEY,               XK_l,           externalpipe,   {.v = openurlcmd } },
      { MODKEY,               XK_y,           externalpipe,   {.v = copyurlcmd } },
      { MODKEY,               XK_o,           externalpipe,   {.v = copyoutput } },
      { TERMMOD,              XK_Return,      newterm,        {.i =  0} },
    };

    /*
     * Special keys (change & recompile st.info accordingly)
     *
     * Mask value:
     * * Use XK_ANY_MOD to match the key no matter modifiers state
     * * Use XK_NO_MOD to match the key alone (no modifiers)
     * appkey value:
     * * 0: no value
     * * > 0: keypad application mode enabled
     * *   = 2: term.numlock = 1
     * * < 0: keypad application mode disabled
     * appcursor value:
     * * 0: no value
     * * > 0: cursor application mode enabled
     * * < 0: cursor application mode disabled
     * crlf value
     * * 0: no value
     * * > 0: crlf mode is enabled
     * * < 0: crlf mode is disabled
     *
     * Be careful with the order of the definitions because st searches in
     * this table sequentially, so any XK_ANY_MOD must be in the last
     * position for a key.
     */

    /*
     * If you want keys other than the X11 function keys (0xFD00 - 0xFFFF)
     * to be mapped below, add them to this array.
     */
    static KeySym mappedkeys[] = { -1 };

    /*
     * This is the huge key array which defines all compatibility to the Linux
     * world. Please decide about changes wisely.
     */
    static Key key[] = {
      /* keysym           mask            string      appkey appcursor */
      { XK_KP_Home,       ShiftMask,      "\033[2J",       0,   -1},
      { XK_KP_Home,       ShiftMask,      "\033[1;2H",     0,   +1},
      { XK_KP_Home,       XK_ANY_MOD,     "\033[H",        0,   -1},
      { XK_KP_Home,       XK_ANY_MOD,     "\033[1~",       0,   +1},
      { XK_KP_Up,         XK_ANY_MOD,     "\033Ox",       +1,    0},
      { XK_KP_Up,         XK_ANY_MOD,     "\033[A",        0,   -1},
      { XK_KP_Up,         XK_ANY_MOD,     "\033OA",        0,   +1},
      { XK_KP_Down,       XK_ANY_MOD,     "\033Or",       +1,    0},
      { XK_KP_Down,       XK_ANY_MOD,     "\033[B",        0,   -1},
      { XK_KP_Down,       XK_ANY_MOD,     "\033OB",        0,   +1},
      { XK_KP_Left,       XK_ANY_MOD,     "\033Ot",       +1,    0},
      { XK_KP_Left,       XK_ANY_MOD,     "\033[D",        0,   -1},
      { XK_KP_Left,       XK_ANY_MOD,     "\033OD",        0,   +1},
      { XK_KP_Right,      XK_ANY_MOD,     "\033Ov",       +1,    0},
      { XK_KP_Right,      XK_ANY_MOD,     "\033[C",        0,   -1},
      { XK_KP_Right,      XK_ANY_MOD,     "\033OC",        0,   +1},
      { XK_KP_Prior,      ShiftMask,      "\033[5;2~",     0,    0},
      { XK_KP_Prior,      XK_ANY_MOD,     "\033[5~",       0,    0},
      { XK_KP_Begin,      XK_ANY_MOD,     "\033[E",        0,    0},
      { XK_KP_End,        ControlMask,    "\033[J",       -1,    0},
      { XK_KP_End,        ControlMask,    "\033[1;5F",    +1,    0},
      { XK_KP_End,        ShiftMask,      "\033[K",       -1,    0},
      { XK_KP_End,        ShiftMask,      "\033[1;2F",    +1,    0},
      { XK_KP_End,        XK_ANY_MOD,     "\033[4~",       0,    0},
      { XK_KP_Next,       ShiftMask,      "\033[6;2~",     0,    0},
      { XK_KP_Next,       XK_ANY_MOD,     "\033[6~",       0,    0},
      { XK_KP_Insert,     ShiftMask,      "\033[2;2~",    +1,    0},
      { XK_KP_Insert,     ShiftMask,      "\033[4l",      -1,    0},
      { XK_KP_Insert,     ControlMask,    "\033[L",       -1,    0},
      { XK_KP_Insert,     ControlMask,    "\033[2;5~",    +1,    0},
      { XK_KP_Insert,     XK_ANY_MOD,     "\033[4h",      -1,    0},
      { XK_KP_Insert,     XK_ANY_MOD,     "\033[2~",      +1,    0},
      { XK_KP_Delete,     ControlMask,    "\033[M",       -1,    0},
      { XK_KP_Delete,     ControlMask,    "\033[3;5~",    +1,    0},
      { XK_KP_Delete,     ShiftMask,      "\033[2K",      -1,    0},
      { XK_KP_Delete,     ShiftMask,      "\033[3;2~",    +1,    0},
      { XK_KP_Delete,     XK_ANY_MOD,     "\033[3~",      -1,    0},
      { XK_KP_Delete,     XK_ANY_MOD,     "\033[3~",      +1,    0},
      { XK_KP_Multiply,   XK_ANY_MOD,     "\033Oj",       +2,    0},
      { XK_KP_Add,        XK_ANY_MOD,     "\033Ok",       +2,    0},
      { XK_KP_Enter,      XK_ANY_MOD,     "\033OM",       +2,    0},
      { XK_KP_Enter,      XK_ANY_MOD,     "\r",           -1,    0},
      { XK_KP_Subtract,   XK_ANY_MOD,     "\033Om",       +2,    0},
      { XK_KP_Decimal,    XK_ANY_MOD,     "\033On",       +2,    0},
      { XK_KP_Divide,     XK_ANY_MOD,     "\033Oo",       +2,    0},
      { XK_KP_0,          XK_ANY_MOD,     "\033Op",       +2,    0},
      { XK_KP_1,          XK_ANY_MOD,     "\033Oq",       +2,    0},
      { XK_KP_2,          XK_ANY_MOD,     "\033Or",       +2,    0},
      { XK_KP_3,          XK_ANY_MOD,     "\033Os",       +2,    0},
      { XK_KP_4,          XK_ANY_MOD,     "\033Ot",       +2,    0},
      { XK_KP_5,          XK_ANY_MOD,     "\033Ou",       +2,    0},
      { XK_KP_6,          XK_ANY_MOD,     "\033Ov",       +2,    0},
      { XK_KP_7,          XK_ANY_MOD,     "\033Ow",       +2,    0},
      { XK_KP_8,          XK_ANY_MOD,     "\033Ox",       +2,    0},
      { XK_KP_9,          XK_ANY_MOD,     "\033Oy",       +2,    0},
      { XK_Up,            ShiftMask,      "\033[1;2A",     0,    0},
      { XK_Up,            Mod1Mask,       "\033[1;3A",     0,    0},
      { XK_Up,         ShiftMask|Mod1Mask,"\033[1;4A",     0,    0},
      { XK_Up,            ControlMask,    "\033[1;5A",     0,    0},
      { XK_Up,      ShiftMask|ControlMask,"\033[1;6A",     0,    0},
      { XK_Up,       ControlMask|Mod1Mask,"\033[1;7A",     0,    0},
      { XK_Up,ShiftMask|ControlMask|Mod1Mask,"\033[1;8A",  0,    0},
      { XK_Up,            XK_ANY_MOD,     "\033[A",        0,   -1},
      { XK_Up,            XK_ANY_MOD,     "\033OA",        0,   +1},
      { XK_Down,          ShiftMask,      "\033[1;2B",     0,    0},
      { XK_Down,          Mod1Mask,       "\033[1;3B",     0,    0},
      { XK_Down,       ShiftMask|Mod1Mask,"\033[1;4B",     0,    0},
      { XK_Down,          ControlMask,    "\033[1;5B",     0,    0},
      { XK_Down,    ShiftMask|ControlMask,"\033[1;6B",     0,    0},
      { XK_Down,     ControlMask|Mod1Mask,"\033[1;7B",     0,    0},
      { XK_Down,ShiftMask|ControlMask|Mod1Mask,"\033[1;8B",0,    0},
      { XK_Down,          XK_ANY_MOD,     "\033[B",        0,   -1},
      { XK_Down,          XK_ANY_MOD,     "\033OB",        0,   +1},
      { XK_Left,          ShiftMask,      "\033[1;2D",     0,    0},
      { XK_Left,          Mod1Mask,       "\033[1;3D",     0,    0},
      { XK_Left,       ShiftMask|Mod1Mask,"\033[1;4D",     0,    0},
      { XK_Left,          ControlMask,    "\033[1;5D",     0,    0},
      { XK_Left,    ShiftMask|ControlMask,"\033[1;6D",     0,    0},
      { XK_Left,     ControlMask|Mod1Mask,"\033[1;7D",     0,    0},
      { XK_Left,ShiftMask|ControlMask|Mod1Mask,"\033[1;8D",0,    0},
      { XK_Left,          XK_ANY_MOD,     "\033[D",        0,   -1},
      { XK_Left,          XK_ANY_MOD,     "\033OD",        0,   +1},
      { XK_Right,         ShiftMask,      "\033[1;2C",     0,    0},
      { XK_Right,         Mod1Mask,       "\033[1;3C",     0,    0},
      { XK_Right,      ShiftMask|Mod1Mask,"\033[1;4C",     0,    0},
      { XK_Right,         ControlMask,    "\033[1;5C",     0,    0},
      { XK_Right,   ShiftMask|ControlMask,"\033[1;6C",     0,    0},
      { XK_Right,    ControlMask|Mod1Mask,"\033[1;7C",     0,    0},
      { XK_Right,ShiftMask|ControlMask|Mod1Mask,"\033[1;8C",0,   0},
      { XK_Right,         XK_ANY_MOD,     "\033[C",        0,   -1},
      { XK_Right,         XK_ANY_MOD,     "\033OC",        0,   +1},
      { XK_ISO_Left_Tab,  ShiftMask,      "\033[Z",        0,    0},
      { XK_Return,        Mod1Mask,       "\033\r",        0,    0},
      { XK_Return,        XK_ANY_MOD,     "\r",            0,    0},
      { XK_Insert,        ShiftMask,      "\033[4l",      -1,    0},
      { XK_Insert,        ShiftMask,      "\033[2;2~",    +1,    0},
      { XK_Insert,        ControlMask,    "\033[L",       -1,    0},
      { XK_Insert,        ControlMask,    "\033[2;5~",    +1,    0},
      { XK_Insert,        XK_ANY_MOD,     "\033[4h",      -1,    0},
      { XK_Insert,        XK_ANY_MOD,     "\033[2~",      +1,    0},
      { XK_Delete,        ControlMask,    "\033[M",       -1,    0},
      { XK_Delete,        ControlMask,    "\033[3;5~",    +1,    0},
      { XK_Delete,        ShiftMask,      "\033[2K",      -1,    0},
      { XK_Delete,        ShiftMask,      "\033[3;2~",    +1,    0},
      { XK_Delete,        XK_ANY_MOD,     "\033[3~",      -1,    0},
      { XK_Delete,        XK_ANY_MOD,     "\033[3~",      +1,    0},
      { XK_BackSpace,     XK_NO_MOD,      "\177",          0,    0},
      { XK_BackSpace,     Mod1Mask,       "\033\177",      0,    0},
      { XK_Home,          ShiftMask,      "\033[2J",       0,   -1},
      { XK_Home,          ShiftMask,      "\033[1;2H",     0,   +1},
      { XK_Home,          XK_ANY_MOD,     "\033[H",        0,   -1},
      { XK_Home,          XK_ANY_MOD,     "\033[1~",       0,   +1},
      { XK_End,           ControlMask,    "\033[J",       -1,    0},
      { XK_End,           ControlMask,    "\033[1;5F",    +1,    0},
      { XK_End,           ShiftMask,      "\033[K",       -1,    0},
      { XK_End,           ShiftMask,      "\033[1;2F",    +1,    0},
      { XK_End,           XK_ANY_MOD,     "\033[4~",       0,    0},
      { XK_Prior,         ControlMask,    "\033[5;5~",     0,    0},
      { XK_Prior,         ShiftMask,      "\033[5;2~",     0,    0},
      { XK_Prior,         XK_ANY_MOD,     "\033[5~",       0,    0},
      { XK_Next,          ControlMask,    "\033[6;5~",     0,    0},
      { XK_Next,          ShiftMask,      "\033[6;2~",     0,    0},
      { XK_Next,          XK_ANY_MOD,     "\033[6~",       0,    0},
      { XK_F1,            XK_NO_MOD,      "\033OP" ,       0,    0},
      { XK_F1, /* F13 */  ShiftMask,      "\033[1;2P",     0,    0},
      { XK_F1, /* F25 */  ControlMask,    "\033[1;5P",     0,    0},
      { XK_F1, /* F37 */  Mod4Mask,       "\033[1;6P",     0,    0},
      { XK_F1, /* F49 */  Mod1Mask,       "\033[1;3P",     0,    0},
      { XK_F1, /* F61 */  Mod3Mask,       "\033[1;4P",     0,    0},
      { XK_F2,            XK_NO_MOD,      "\033OQ" ,       0,    0},
      { XK_F2, /* F14 */  ShiftMask,      "\033[1;2Q",     0,    0},
      { XK_F2, /* F26 */  ControlMask,    "\033[1;5Q",     0,    0},
      { XK_F2, /* F38 */  Mod4Mask,       "\033[1;6Q",     0,    0},
      { XK_F2, /* F50 */  Mod1Mask,       "\033[1;3Q",     0,    0},
      { XK_F2, /* F62 */  Mod3Mask,       "\033[1;4Q",     0,    0},
      { XK_F3,            XK_NO_MOD,      "\033OR" ,       0,    0},
      { XK_F3, /* F15 */  ShiftMask,      "\033[1;2R",     0,    0},
      { XK_F3, /* F27 */  ControlMask,    "\033[1;5R",     0,    0},
      { XK_F3, /* F39 */  Mod4Mask,       "\033[1;6R",     0,    0},
      { XK_F3, /* F51 */  Mod1Mask,       "\033[1;3R",     0,    0},
      { XK_F3, /* F63 */  Mod3Mask,       "\033[1;4R",     0,    0},
      { XK_F4,            XK_NO_MOD,      "\033OS" ,       0,    0},
      { XK_F4, /* F16 */  ShiftMask,      "\033[1;2S",     0,    0},
      { XK_F4, /* F28 */  ControlMask,    "\033[1;5S",     0,    0},
      { XK_F4, /* F40 */  Mod4Mask,       "\033[1;6S",     0,    0},
      { XK_F4, /* F52 */  Mod1Mask,       "\033[1;3S",     0,    0},
      { XK_F5,            XK_NO_MOD,      "\033[15~",      0,    0},
      { XK_F5, /* F17 */  ShiftMask,      "\033[15;2~",    0,    0},
      { XK_F5, /* F29 */  ControlMask,    "\033[15;5~",    0,    0},
      { XK_F5, /* F41 */  Mod4Mask,       "\033[15;6~",    0,    0},
      { XK_F5, /* F53 */  Mod1Mask,       "\033[15;3~",    0,    0},
      { XK_F6,            XK_NO_MOD,      "\033[17~",      0,    0},
      { XK_F6, /* F18 */  ShiftMask,      "\033[17;2~",    0,    0},
      { XK_F6, /* F30 */  ControlMask,    "\033[17;5~",    0,    0},
      { XK_F6, /* F42 */  Mod4Mask,       "\033[17;6~",    0,    0},
      { XK_F6, /* F54 */  Mod1Mask,       "\033[17;3~",    0,    0},
      { XK_F7,            XK_NO_MOD,      "\033[18~",      0,    0},
      { XK_F7, /* F19 */  ShiftMask,      "\033[18;2~",    0,    0},
      { XK_F7, /* F31 */  ControlMask,    "\033[18;5~",    0,    0},
      { XK_F7, /* F43 */  Mod4Mask,       "\033[18;6~",    0,    0},
      { XK_F7, /* F55 */  Mod1Mask,       "\033[18;3~",    0,    0},
      { XK_F8,            XK_NO_MOD,      "\033[19~",      0,    0},
      { XK_F8, /* F20 */  ShiftMask,      "\033[19;2~",    0,    0},
      { XK_F8, /* F32 */  ControlMask,    "\033[19;5~",    0,    0},
      { XK_F8, /* F44 */  Mod4Mask,       "\033[19;6~",    0,    0},
      { XK_F8, /* F56 */  Mod1Mask,       "\033[19;3~",    0,    0},
      { XK_F9,            XK_NO_MOD,      "\033[20~",      0,    0},
      { XK_F9, /* F21 */  ShiftMask,      "\033[20;2~",    0,    0},
      { XK_F9, /* F33 */  ControlMask,    "\033[20;5~",    0,    0},
      { XK_F9, /* F45 */  Mod4Mask,       "\033[20;6~",    0,    0},
      { XK_F9, /* F57 */  Mod1Mask,       "\033[20;3~",    0,    0},
      { XK_F10,           XK_NO_MOD,      "\033[21~",      0,    0},
      { XK_F10, /* F22 */ ShiftMask,      "\033[21;2~",    0,    0},
      { XK_F10, /* F34 */ ControlMask,    "\033[21;5~",    0,    0},
      { XK_F10, /* F46 */ Mod4Mask,       "\033[21;6~",    0,    0},
      { XK_F10, /* F58 */ Mod1Mask,       "\033[21;3~",    0,    0},
      { XK_F11,           XK_NO_MOD,      "\033[23~",      0,    0},
      { XK_F11, /* F23 */ ShiftMask,      "\033[23;2~",    0,    0},
      { XK_F11, /* F35 */ ControlMask,    "\033[23;5~",    0,    0},
      { XK_F11, /* F47 */ Mod4Mask,       "\033[23;6~",    0,    0},
      { XK_F11, /* F59 */ Mod1Mask,       "\033[23;3~",    0,    0},
      { XK_F12,           XK_NO_MOD,      "\033[24~",      0,    0},
      { XK_F12, /* F24 */ ShiftMask,      "\033[24;2~",    0,    0},
      { XK_F12, /* F36 */ ControlMask,    "\033[24;5~",    0,    0},
      { XK_F12, /* F48 */ Mod4Mask,       "\033[24;6~",    0,    0},
      { XK_F12, /* F60 */ Mod1Mask,       "\033[24;3~",    0,    0},
      { XK_F13,           XK_NO_MOD,      "\033[1;2P",     0,    0},
      { XK_F14,           XK_NO_MOD,      "\033[1;2Q",     0,    0},
      { XK_F15,           XK_NO_MOD,      "\033[1;2R",     0,    0},
      { XK_F16,           XK_NO_MOD,      "\033[1;2S",     0,    0},
      { XK_F17,           XK_NO_MOD,      "\033[15;2~",    0,    0},
      { XK_F18,           XK_NO_MOD,      "\033[17;2~",    0,    0},
      { XK_F19,           XK_NO_MOD,      "\033[18;2~",    0,    0},
      { XK_F20,           XK_NO_MOD,      "\033[19;2~",    0,    0},
      { XK_F21,           XK_NO_MOD,      "\033[20;2~",    0,    0},
      { XK_F22,           XK_NO_MOD,      "\033[21;2~",    0,    0},
      { XK_F23,           XK_NO_MOD,      "\033[23;2~",    0,    0},
      { XK_F24,           XK_NO_MOD,      "\033[24;2~",    0,    0},
      { XK_F25,           XK_NO_MOD,      "\033[1;5P",     0,    0},
      { XK_F26,           XK_NO_MOD,      "\033[1;5Q",     0,    0},
      { XK_F27,           XK_NO_MOD,      "\033[1;5R",     0,    0},
      { XK_F28,           XK_NO_MOD,      "\033[1;5S",     0,    0},
      { XK_F29,           XK_NO_MOD,      "\033[15;5~",    0,    0},
      { XK_F30,           XK_NO_MOD,      "\033[17;5~",    0,    0},
      { XK_F31,           XK_NO_MOD,      "\033[18;5~",    0,    0},
      { XK_F32,           XK_NO_MOD,      "\033[19;5~",    0,    0},
      { XK_F33,           XK_NO_MOD,      "\033[20;5~",    0,    0},
      { XK_F34,           XK_NO_MOD,      "\033[21;5~",    0,    0},
      { XK_F35,           XK_NO_MOD,      "\033[23;5~",    0,    0},
    };

    /*
     * Selection types' masks.
     * Use the same masks as usual.
     * Button1Mask is always unset, to make masks match between ButtonPress.
     * ButtonRelease and MotionNotify.
     * If no match is found, regular selection is used.
     */
    static uint selmasks[] = {
      [SEL_RECTANGULAR] = Mod1Mask,
    };

    /*
     * Printable characters in ASCII, used to estimate the advance width
     * of single wide characters.
     */
    static char ascii_printable[] =
    " !\"#$%&'()*+,-./0123456789:;<=>?"
    "@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_"
    "`abcdefghijklmnopqrstuvwxyz{|}~";
  '';
}
