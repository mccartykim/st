{ lib }:

# Schema for siduck/st (st-snazzy).
#
# Composes specs from `_schema-specs.nix` in upstream config.def.h order,
# overriding defaults where snazzy ships different values, and renames the
# `forcemousemod` spec to its C identifier `forceselmod` (same semantics).

let
  s = import ./_schema-specs.nix { inherit lib; };
  inherit (s) specs mkColorsSpec gruvboxColors;
in
{
  schema = [
    # ─── Appearance ────────────────────────────────────────────────────
    (specs.font // {
      default = "JetBrainsMono Nerd Font :pixelsize=15:antialias=true:autohint=true";
    })
    (specs.font2 // {
      default = [ "JetBrainsMono Nerd Font :pixelsize=15:antialias=true:autohint=true" ];
    })
    (specs.borderpx // { default = 0; })

    # ─── Shell / exec ──────────────────────────────────────────────────
    specs.shell
    specs.utmp
    specs.stty_args
    specs.vtiden

    # ─── Cell metrics ──────────────────────────────────────────────────
    specs.cwscale
    specs.chscale
    specs.worddelimiters

    # ─── Timeouts / latency ────────────────────────────────────────────
    specs.doubleclicktimeout
    specs.tripleclicktimeout
    specs.allowaltscreen
    specs.minlatency
    specs.maxlatency
    specs.su_timeout                # snazzy extra
    specs.blinktimeout
    specs.ximspot_update_interval   # snazzy extra
    specs.cursorthickness

    # ─── Boxdraw ───────────────────────────────────────────────────────
    specs.boxdraw                   # snazzy extra
    specs.boxdraw_bold              # snazzy extra
    specs.boxdraw_braille           # snazzy extra

    # ─── Misc ──────────────────────────────────────────────────────────
    specs.bellvolume
    specs.termname
    specs.tabspaces
    specs.alpha                     # snazzy extra

    # ─── Color palette (slots: bg=258, fg=259) ─────────────────────────
    (mkColorsSpec { bgSlot = 258; fgSlot = 259; defaults = gruvboxColors // { foreground = "#ffffff"; }; })

    # ─── Default color indices ─────────────────────────────────────────
    specs.defaultfg
    specs.defaultbg
    specs.defaultcs
    specs.defaultrcs

    # ─── Cursor + geometry ─────────────────────────────────────────────
    (specs.cursorshape // {
      default = 1;  # snazzy's blinking block
    })
    specs.cols
    specs.rows

    # ─── Mouse cursor ──────────────────────────────────────────────────
    specs.mouseshape
    specs.mousefg
    specs.mousebg
    specs.defaultattr

    # ─── Modifier masks ────────────────────────────────────────────────
    specs.ignoremod
    # Snazzy renamed vanilla's `forcemousemod` to `forceselmod`. The Nix
    # option name stays `forcemousemod` for cross-fork API stability;
    # only the C identifier changes.
    (specs.forcemousemod // { cIdentifier = "forceselmod"; })
  ];

  defaultExtraConfig = builtins.readFile ./_extraConfig/snazzy.c;
}
