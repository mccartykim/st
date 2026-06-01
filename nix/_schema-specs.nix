{ lib }:

# Shared library of option specs + emitters + color helpers used by the
# per-fork schemas (_schema-vanilla.nix, _schema-snazzy.nix, _schema-luke.nix).
#
# Internal symbol (_-prefix). Each fork picks specs by name and provides
# its own ordered schema list; this file holds the building blocks so
# differences between forks stay narrow.

let
  # ─── Emitters ────────────────────────────────────────────────────────
  escapeCQuote = lib.replaceStrings [ ''"'' ] [ ''\"'' ];
  cString = s: ''"${escapeCQuote s}"'';
  cWString = s: ''L"${escapeCQuote s}"'';
  cNullableString = s: if s == null then "NULL" else cString s;
  cExpr = s: s;
  cInt = n: toString n;
  cBool = b: if b then "1" else "0";
  trimTrailingZeros = s:
    if lib.hasSuffix "0" s && !lib.hasSuffix ".0" s
    then trimTrailingZeros (lib.removeSuffix "0" s)
    else s;
  cFloat = f:
    let s = toString f;
    in if lib.hasInfix "." s then trimTrailingZeros s else s;
  cStringList = xs:
    "{ " + lib.concatStringsSep ", " (map cString xs) + " }";

  emitters = {
    inherit cString cWString cNullableString cExpr cInt cBool cFloat cStringList;
  };

  # ─── Color helpers ───────────────────────────────────────────────────
  ansiOrder = [ "black" "red" "green" "yellow" "blue" "magenta" "cyan" "white" ];

  # Gruvbox palette (used by snazzy and luke).
  gruvboxColors = {
    ansi = {
      black = "#282828"; red = "#cc241d"; green = "#98971a"; yellow = "#d79921";
      blue = "#458588"; magenta = "#b16286"; cyan = "#689d6a"; white = "#a89984";
    };
    bright = {
      black = "#928374"; red = "#fb4934"; green = "#b8bb26"; yellow = "#fabd2f";
      blue = "#83a598"; magenta = "#d3869b"; cyan = "#8ec07c"; white = "#ebdbb2";
    };
    extended = [ ];
    cursor = "#add8e6";
    reverseCursor = "#555555";
    background = "#282828";
    foreground = "#ebdbb2";
  };

  # X11 named-color palette (vanilla's default).
  vanillaColors = {
    ansi = {
      black = "black"; red = "red3"; green = "green3"; yellow = "yellow3";
      blue = "blue2"; magenta = "magenta3"; cyan = "cyan3"; white = "gray90";
    };
    bright = {
      black = "gray50"; red = "red"; green = "green"; yellow = "yellow";
      blue = "#5c5cff"; magenta = "magenta"; cyan = "cyan"; white = "white";
    };
    extended = [ ];
    cursor = "#cccccc";
    reverseCursor = "#555555";
    background = "black";
    foreground = "gray90";
  };

  # Luke's gruvbox-with-cream-fg variant.
  lukeColors = gruvboxColors // {
    foreground = "#ebdbb2";  # explicit; same as gruvboxColors but kept here
                             # so future luke tweaks are obvious.
  };

  # Renders the 260-entry colorname[] array. `bgSlot`/`fgSlot` differ per
  # fork: vanilla puts foreground at [258] and background at [259];
  # snazzy/luke swap them.
  mkRenderColors = { bgSlot, fgSlot }: colors:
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
      slotComment = slot:
        if slot == bgSlot then "${toString slot} -> bg"
        else if slot == fgSlot then "${toString slot} -> fg"
        else if slot == 256 then "${toString slot} -> cursor"
        else if slot == 257 then "${toString slot} -> rev cursor"
        else toString slot;
      slotValue = slot:
        if slot == bgSlot then colors.background
        else if slot == fgSlot then colors.foreground
        else if slot == 256 then colors.cursor
        else if slot == 257 then colors.reverseCursor
        else throw "unreachable colorname slot ${toString slot}";
      tailRows = map (slot:
        ''  "${slotValue slot}", /* ${slotComment slot} */''
      ) [ 256 257 258 259 ];
    in lib.concatStringsSep "\n" ([
      "/* Terminal colors (16 first used in escape sequence) */"
      "static const char *colorname[] = {"
    ] ++ ansiRows ++ brightRows ++ extendedRows ++ [
      ''  [255] = 0,''
    ] ++ tailRows ++ [ "};" ]);

  mkColorXresources = { bgSlot, fgSlot }:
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
      { name = "background";  xtype = "STRING"; addrOf = "&colorname[${toString bgSlot}]"; }
      { name = "foreground";  xtype = "STRING"; addrOf = "&colorname[${toString fgSlot}]"; }
      { name = "cursorColor"; xtype = "STRING"; addrOf = "&colorname[256]"; }
    ];

  colorsType = lib.types.submodule {
    options = {
      ansi = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs ansiOrder (_: lib.mkOption {
            type = lib.types.str;
            description = "Hex color.";
          });
        };
        description = "ANSI colors 0-7.";
      };
      bright = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs ansiOrder (_: lib.mkOption {
            type = lib.types.str;
            description = "Bright ANSI color hex.";
          });
        };
        description = "Bright ANSI colors 8-15.";
      };
      extended = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Extended palette slots 16..254 (sparse).";
      };
      cursor = lib.mkOption { type = lib.types.str; description = "Cursor color (slot 256)."; };
      reverseCursor = lib.mkOption { type = lib.types.str; description = "Reverse cursor color (slot 257)."; };
      background = lib.mkOption { type = lib.types.str; description = "Background color."; };
      foreground = lib.mkOption { type = lib.types.str; description = "Foreground color."; };
    };
  };

  # Constructor: produce a "colors" schema entry tuned to a fork's slot
  # layout and default palette.
  mkColorsSpec = { bgSlot, fgSlot, defaults }: {
    name = "colors";
    standalone = true;
    cIdentifier = "colorname";
    render = mkRenderColors { inherit bgSlot fgSlot; };
    default = defaults;
    type = colorsType;
    description = ''
      Terminal color palette. Slots 0..7 = ANSI, 8..15 = bright ANSI,
      16..254 = extended (sparse), 255 = NULL sentinel, 256 = cursor,
      257 = reverse cursor; foreground/background occupy slots ${toString fgSlot}
      and ${toString bgSlot} respectively (their order in C differs between
      vanilla and patched forks).
    '';
    xresources = mkColorXresources { inherit bgSlot fgSlot; };
  };

  # ─── Spec library: scalar options shared across forks ────────────────
  #
  # Each entry is a complete spec. Forks pick from this attrset by name
  # and may override `default` (or other fields) inline.
  specs = {
    font = {
      name = "font";
      storage = "static";
      cType = "char *";
      cIdentifier = "font";
      emit = cString;
      default = "Liberation Mono:pixelsize=12:antialias=true:autohint=true";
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
    };

    font2 = {
      name = "font2";
      storage = "static";
      cType = "char *";
      cIdentifier = "font2";
      arrayLen = "[]";
      emit = list:
        "{ " + lib.concatStringsSep ", " (map cString list) + " }";
      default = [ ];
      type = lib.types.listOf lib.types.str;
      description = "Fallback fonts tried when the primary font lacks a glyph.";
      xresources = [
        { name = "fontalt0"; xtype = "STRING"; addrOf = "&font2[0]"; }
      ];
    };

    borderpx = {
      name = "borderpx";
      storage = "static";
      cType = "int";
      cIdentifier = "borderpx";
      emit = cInt;
      default = 2;
      type = lib.types.int;
      description = "Padding (px) between terminal cells and window border.";
      xresource = { name = "borderpx"; xtype = "INTEGER"; };
    };

    shell = {
      name = "shell";
      storage = "static";
      cType = "char *";
      cIdentifier = "shell";
      emit = cString;
      default = "/bin/sh";
      type = lib.types.str;
      description = ''
        Shell to exec. Precedence: -e arg > scroll/utmp > $SHELL > /etc/passwd > this.
      '';
      leadingComment = ''
        /*
         * What program is execed by st depends of these precedence rules:
         * 1: program passed with -e
         * 2: scroll and/or utmp
         * 3: SHELL environment variable
         * 4: value of shell in /etc/passwd
         * 5: value of shell in config.h
         */'';
      xresource = { name = "shell"; xtype = "STRING"; };
    };

    utmp = {
      name = "utmp";
      storage = "";
      cType = "char *";
      cIdentifier = "utmp";
      emit = cNullableString;
      default = null;
      type = lib.types.nullOr lib.types.str;
      description = "utmp argument; null emits NULL.";
    };

    # Vanilla / Luke only.
    scroll = {
      name = "scroll";
      storage = "";
      cType = "char *";
      cIdentifier = "scroll";
      emit = cNullableString;
      default = null;
      type = lib.types.nullOr lib.types.str;
      description = ''Scroll program; set to e.g. "scroll" to enable.'';
      leadingComment = ''/* scroll program: to enable use a string like "scroll" */'';
    };

    stty_args = {
      name = "stty_args";
      storage = "";
      cType = "char *";
      cIdentifier = "stty_args";
      emit = cString;
      default = "stty raw pass8 nl -echo -iexten -cstopb 38400";
      type = lib.types.str;
      description = "Arguments passed to stty(1) for the slave PTY.";
    };

    vtiden = {
      name = "vtiden";
      storage = "";
      cType = "char *";
      cIdentifier = "vtiden";
      emit = cString;
      default = "\\033[?6c";
      type = lib.types.str;
      description = "DA / DECID response sequence.";
      leadingComment = ''/* identification sequence returned in DA and DECID */'';
    };

    cwscale = {
      name = "cwscale";
      storage = "static";
      cType = "float";
      cIdentifier = "cwscale";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Character cell width multiplier (kerning).";
      leadingComment = ''/* Kerning / character bounding-box multipliers */'';
      xresource = { name = "cwscale"; xtype = "FLOAT"; };
    };

    chscale = {
      name = "chscale";
      storage = "static";
      cType = "float";
      cIdentifier = "chscale";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Character cell height multiplier (line spacing).";
      xresource = { name = "chscale"; xtype = "FLOAT"; };
    };

    worddelimiters = {
      name = "worddelimiters";
      storage = "";
      cType = "wchar_t *";
      cIdentifier = "worddelimiters";
      emit = cWString;
      default = " ";
      type = lib.types.str;
      description = "Characters delimiting words for double-click selection.";
      leadingComment = ''
        /*
         * word delimiter string
         *
         * More advanced example: L" `'\"()[]{}"
         */'';
    };

    doubleclicktimeout = {
      name = "doubleclicktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "doubleclicktimeout";
      emit = cInt;
      default = 300;
      type = lib.types.ints.unsigned;
      description = "Double-click selection window (ms).";
      leadingComment = ''/* selection timeouts (in milliseconds) */'';
    };

    tripleclicktimeout = {
      name = "tripleclicktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "tripleclicktimeout";
      emit = cInt;
      default = 600;
      type = lib.types.ints.unsigned;
      description = "Triple-click selection window (ms).";
    };

    allowaltscreen = {
      name = "allowaltscreen";
      storage = "";
      cType = "int";
      cIdentifier = "allowaltscreen";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "Enable (1) or disable (0) the alternate screen buffer.";
      leadingComment = ''/* alt screens */'';
    };

    # Vanilla + Luke only.
    allowwindowops = {
      name = "allowwindowops";
      storage = "";
      cType = "int";
      cIdentifier = "allowwindowops";
      emit = cInt;
      default = 0;
      type = lib.types.int;
      description = ''
        Allow insecure non-interactive window operations (e.g. clipboard
        manipulation from terminal apps). 0 = deny, 1 = allow.
      '';
      leadingComment = ''
        /* allow certain non-interactive (insecure) window operations such as:
           setting the clipboard text */'';
    };

    minlatency = {
      name = "minlatency";
      storage = "static";
      cType = "double";
      cIdentifier = "minlatency";
      emit = cFloat;
      default = 8;
      type = lib.types.either lib.types.int lib.types.float;
      description = "Minimum draw latency (ms). Low values tear/flicker more.";
      leadingComment = ''
        /*
         * draw latency range in ms - from new content/keypress/etc until drawing.
         * within this range, st draws when content stops arriving (idle). mostly it's
         * near minlatency, but it waits longer for slow updates to avoid partial draw.
         * low minlatency will tear/flicker more, as it can "detect" idle too early.
         */'';
    };

    maxlatency = {
      name = "maxlatency";
      storage = "static";
      cType = "double";
      cIdentifier = "maxlatency";
      emit = cFloat;
      default = 33;
      type = lib.types.either lib.types.int lib.types.float;
      description = "Maximum draw latency (ms). See minlatency.";
    };

    # Snazzy-only.
    su_timeout = {
      name = "su_timeout";
      storage = "static";
      cType = "uint";
      cIdentifier = "su_timeout";
      emit = cInt;
      default = 200;
      type = lib.types.ints.unsigned;
      description = ''
        Synchronized-Update timeout (ms). See
        https://gitlab.com/gnachman/iterm2/-/wikis/synchronized-updates-spec
      '';
      leadingComment = ''
        /*
         * Synchronized-Update timeout in ms
         * https://gitlab.com/gnachman/iterm2/-/wikis/synchronized-updates-spec
         */'';
    };

    blinktimeout = {
      name = "blinktimeout";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "blinktimeout";
      emit = cInt;
      default = 800;
      type = lib.types.ints.unsigned;
      description = "Cursor blink interval (ms). 0 disables blinking.";
      leadingComment = ''
        /*
         * blinking timeout (set to 0 to disable blinking) for the terminal blinking
         * attribute.
         */'';
      xresource = { name = "blinktimeout"; xtype = "INTEGER"; };
    };

    # Snazzy-only.
    ximspot_update_interval = {
      name = "ximspot_update_interval";
      storage = "";
      cType = "int";
      cIdentifier = "ximspot_update_interval";
      emit = cInt;
      default = 1000;
      type = lib.types.int;
      description = "XIM spot update interval (ms).";
      leadingComment = ''
        /*
         * interval (in milliseconds) between each successive call to ximspot. This
         * improves terminal performance while not reducing functionality to those
         * whom need XIM support.
         */'';
      xresource = { name = "ximspot_update_interval"; xtype = "INTEGER"; };
    };

    cursorthickness = {
      name = "cursorthickness";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cursorthickness";
      emit = cInt;
      default = 2;
      type = lib.types.ints.unsigned;
      description = "Thickness (px) of underline/bar cursors.";
      leadingComment = ''/* thickness of underline and bar cursors */'';
    };

    # Snazzy + Luke (different defaults per fork).
    boxdraw = {
      name = "boxdraw";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = ''
        1: render U2500-U259F line/block chars without using the font for
        perfect cell alignment. 0: use font for all.
      '';
      leadingComment = ''
        /*
         * 1: render most of the lines/blocks characters without using the font for
         *    perfect alignment between cells (U2500 - U259F except dashes/diagonals).
         *    Bold affects lines thickness if boxdraw_bold is not 0. Italic is ignored.
         * 0: disable (render all U25XX glyphs normally from the font).
         */'';
    };

    boxdraw_bold = {
      name = "boxdraw_bold";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw_bold";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "If 1, bold attribute thickens boxdraw lines.";
    };

    boxdraw_braille = {
      name = "boxdraw_braille";
      storage = "const";
      cType = "int";
      cIdentifier = "boxdraw_braille";
      emit = cInt;
      default = 1;
      type = lib.types.int;
      description = "Braille (U28XX): 1 = render as adjacent pixels, 0 = use font.";
      leadingComment = ''/* braille (U28XX):  1: render as adjacent "pixels",  0: use font */'';
    };

    bellvolume = {
      name = "bellvolume";
      storage = "static";
      cType = "int";
      cIdentifier = "bellvolume";
      emit = cInt;
      default = 0;
      type = lib.types.ints.between (-100) 100;
      description = "Bell volume [-100, 100]; 0 disables.";
      leadingComment = ''
        /*
         * bell volume. It must be a value between -100 and 100. Use 0 for disabling
         * it
         */'';
      xresource = { name = "bellvolume"; xtype = "INTEGER"; };
    };

    termname = {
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
    };

    tabspaces = {
      name = "tabspaces";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "tabspaces";
      emit = cInt;
      default = 8;
      type = lib.types.ints.unsigned;
      description = ''
        Spaces per tab. Changing this requires updating st.info's »it«
        terminfo entry and reinstalling.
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
    };

    # Snazzy + Luke.
    alpha = {
      name = "alpha";
      storage = "";
      cType = "float";
      cIdentifier = "alpha";
      emit = cFloat;
      default = 1.0;
      type = lib.types.float;
      description = "Background opacity (0.0 = transparent, 1.0 = opaque).";
      leadingComment = ''/* bg opacity */'';
      xresource = { name = "alpha"; xtype = "FLOAT"; };
    };

    # Luke-only.
    alphaOffset = {
      name = "alphaOffset";
      storage = "";
      cType = "float";
      cIdentifier = "alphaOffset";
      emit = cFloat;
      default = 0.0;
      type = lib.types.float;
      description = "Additional alpha adjustment (Luke fork extension).";
      xresource = { name = "alphaOffset"; xtype = "FLOAT"; };
    };

    # Luke-only.
    alphaUnfocus = {
      name = "alphaUnfocus";
      storage = "";
      cType = "float";
      cIdentifier = "alphaUnfocus";
      emit = cFloat;
      default = 0.0;
      type = lib.types.float;
      description = ''
        Alpha when the window is unfocused (Luke fork extension). 0.0 in
        upstream is "leave uninitialized", which C zero-fills.
      '';
    };

    defaultfg = {
      name = "defaultfg";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultfg";
      emit = cInt;
      default = 259;  # snazzy/luke default; vanilla overrides to 258
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default foreground.";
      leadingComment = ''
        /*
         * Default colors (colorname index)
         * foreground, background, cursor, reverse cursor
         */'';
    };

    defaultbg = {
      name = "defaultbg";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultbg";
      emit = cInt;
      default = 258;  # snazzy/luke default; vanilla overrides to 259
      type = lib.types.ints.unsigned;
      description = "colorname index used as the default background.";
    };

    defaultcs = {
      name = "defaultcs";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "defaultcs";
      emit = cInt;
      default = 256;
      type = lib.types.ints.unsigned;
      description = "colorname index for the default cursor color.";
    };

    defaultrcs = {
      name = "defaultrcs";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "defaultrcs";
      emit = cInt;
      default = 257;
      type = lib.types.ints.unsigned;
      description = "colorname index for the default reverse cursor.";
    };

    cursorshape = {
      name = "cursorshape";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cursorshape";
      emit = cInt;
      default = 2;  # vanilla/luke default (block); snazzy overrides to 1
      type = lib.types.ints.between 0 8;
      description = ''
        Cursor shape. 2 = block (default), 4 = underline, 6 = bar, 7 = snowman.
        Patched forks may extend with 0/1/3/5/8 for blink variants.
      '';
      leadingComment = ''
        /*
         * Default shape of cursor
         * 2: Block ("█")
         * 4: Underline ("_")
         * 6: Bar ("|")
         * 7: Snowman ("☃")
         */'';
    };

    cols = {
      name = "cols";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "cols";
      emit = cInt;
      default = 80;
      type = lib.types.ints.unsigned;
      description = "Initial terminal width (columns).";
      leadingComment = ''/* Default columns and rows numbers */'';
    };

    rows = {
      name = "rows";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "rows";
      emit = cInt;
      default = 24;
      type = lib.types.ints.unsigned;
      description = "Initial terminal height (rows).";
    };

    mouseshape = {
      name = "mouseshape";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mouseshape";
      emit = cExpr;
      default = "XC_xterm";
      type = lib.types.str;
      description = ''
        Mouse cursor shape. Raw C identifier from <X11/cursorfont.h>
        (e.g. "XC_xterm", "XC_left_ptr"); emitted verbatim.
      '';
      leadingComment = ''/* Default colour and shape of the mouse cursor */'';
    };

    mousefg = {
      name = "mousefg";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mousefg";
      emit = cInt;
      default = 7;
      type = lib.types.ints.unsigned;
      description = "colorname index for mouse cursor foreground.";
    };

    mousebg = {
      name = "mousebg";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "mousebg";
      emit = cInt;
      default = 0;
      type = lib.types.ints.unsigned;
      description = "colorname index for mouse cursor background.";
    };

    defaultattr = {
      name = "defaultattr";
      storage = "static";
      cType = "unsigned int";
      cIdentifier = "defaultattr";
      emit = cInt;
      default = 11;
      type = lib.types.ints.unsigned;
      description = ''
        colorname index used as the "wrong font" indicator when fontconfig
        picks a font that doesn't match the request.
      '';
      leadingComment = ''
        /*
         * Color used to display font attributes when fontconfig selected a font which
         * doesn't match the ones requested.
         */'';
    };

    # Vanilla / Luke C name. Snazzy renames to `forceselmod` (same semantics).
    forcemousemod = {
      name = "forcemousemod";
      storage = "static";
      cType = "uint";
      cIdentifier = "forcemousemod";
      emit = cExpr;
      default = "ShiftMask";
      type = lib.types.str;
      description = ''
        Modifier mask (verbatim C expression) that overrides
        mouse-select/shortcuts while MODE_MOUSE is set. 0 = disabled.
      '';
      leadingComment = ''
        /*
         * Force mouse select/shortcuts while mask is active (when MODE_MOUSE is set).
         * Note that if you want to use ShiftMask with selmasks, set this to an other
         * modifier, set to 0 to not use it.
         */'';
    };

    ignoremod = {
      name = "ignoremod";
      storage = "static";
      cType = "uint";
      cIdentifier = "ignoremod";
      emit = cExpr;
      default = "Mod2Mask|XK_SWITCH_MOD";
      type = lib.types.str;
      description = ''
        X11 state bits to ignore when matching key/button events
        (verbatim C expression). Default ignores numlock + layout switch.
      '';
      leadingComment = ''
        /*
         * State bits to ignore when matching key or button events.  By default,
         * numlock (Mod2Mask) and keyboard layout (XK_SWITCH_MOD) are ignored.
         */'';
    };
  };

  # Strip xresource/xresources fields from a spec — used by vanilla, which
  # doesn't have the suckless xresources patch and so has no `ResourcePref`
  # type defined.
  stripXresources = spec: removeAttrs spec [ "xresource" "xresources" ];

in
{
  inherit emitters specs mkColorsSpec gruvboxColors vanillaColors lukeColors
          stripXresources;
}
