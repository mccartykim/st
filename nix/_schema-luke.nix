{ lib }:

# Schema for LukeSmithxyz/st (st-luke).
#
# Patched fork based on suckless st 0.8.5. Master-tracking, no release
# tags. Shares most extras with snazzy (font2, boxdraw, alpha) but
# adds alphaOffset/alphaUnfocus/allowwindowops and lacks su_timeout/
# ximspot_update_interval/mousescrollincrement. Color slots match snazzy
# (bg=258, fg=259); uses vanilla's `forcemousemod` C identifier.

let
  s = import ./_schema-specs.nix { inherit lib; };
  inherit (s) specs mkColorsSpec lukeColors;
in
{
  schema = [
    # ─── Appearance ────────────────────────────────────────────────────
    (specs.font // {
      default = "mono:pixelsize=12:antialias=true:autohint=true";
    })
    (specs.font2 // {
      default = [ "NotoColorEmoji:pixelsize=10:antialias=true:autohint=true" ];
    })
    specs.borderpx

    # ─── Shell / exec ──────────────────────────────────────────────────
    specs.shell
    specs.utmp
    specs.scroll                    # vanilla+luke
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
    specs.allowwindowops            # vanilla+luke
    specs.minlatency
    specs.maxlatency
    specs.blinktimeout
    specs.cursorthickness

    # ─── Boxdraw ───────────────────────────────────────────────────────
    specs.boxdraw
    (specs.boxdraw_bold // { default = 0; })       # luke default differs
    (specs.boxdraw_braille // { default = 0; })    # luke default differs

    # ─── Misc ──────────────────────────────────────────────────────────
    specs.bellvolume
    specs.termname
    specs.tabspaces
    (specs.alpha // { default = 0.8; })            # luke ships transparent
    specs.alphaOffset                              # luke-only
    specs.alphaUnfocus                             # luke-only

    # ─── Color palette (slots: bg=258, fg=259 — same as snazzy) ───────
    (mkColorsSpec { bgSlot = 258; fgSlot = 259; defaults = lukeColors; })

    # ─── Default color indices ─────────────────────────────────────────
    specs.defaultfg  # 259 (default)
    specs.defaultbg  # 258 (default)
    specs.defaultcs
    specs.defaultrcs
    # Luke's x.c references a separate `background` global (redundant with
    # defaultbg, but referenced by his code).
    {
      name = "background";
      storage = "";
      cType = "unsigned int";
      cIdentifier = "background";
      emit = n: toString n;
      default = 258;
      type = lib.types.ints.unsigned;
      description = "Luke-only: redundant background palette slot (mirrors defaultbg).";
    }

    # ─── Cursor + geometry ─────────────────────────────────────────────
    specs.cursorshape  # default 2 (block) — matches luke
    specs.cols
    specs.rows

    # ─── Mouse cursor ──────────────────────────────────────────────────
    specs.mouseshape
    specs.mousefg
    specs.mousebg
    specs.defaultattr

    # ─── Modifier masks ────────────────────────────────────────────────
    specs.ignoremod
    specs.forcemousemod  # vanilla C name, kept by Luke
  ];

  defaultExtraConfig = builtins.readFile ./_extraConfig/luke.c;
}
