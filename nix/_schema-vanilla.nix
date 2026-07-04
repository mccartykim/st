{ lib }:

# Schema for vanilla suckless st (st.suckless.org), pinned to 0.9.3.
#
# Lean: scalars + color palette only — none of the patched extras
# (font2, boxdraw, alpha, su_timeout, etc.). Color slot layout differs
# from snazzy/luke: vanilla puts foreground at [258] and background at
# [259]; snazzy/luke swap them. Vanilla also lacks the suckless
# xresources patch (no ResourcePref type), so we strip xresource fields
# from every spec to prevent the generator emitting a `resources[]` table
# that would fail to compile.

let
  s = import ./_schema-specs.nix { inherit lib; };
  inherit (s) specs mkColorsSpec vanillaColors stripXresources;
  # Vanilla-flavored spec accessor: strip xresources from any pulled spec.
  v = lib.mapAttrs (_n: stripXresources) specs;
in
{
  schema = map stripXresources [
    # ─── Appearance ────────────────────────────────────────────────────
    (v.font // {
      default = "Liberation Mono:pixelsize=12:antialias=true:autohint=true";
    })
    v.borderpx

    # ─── Shell / exec ──────────────────────────────────────────────────
    v.shell
    v.utmp
    v.scroll                    # vanilla-only
    v.stty_args
    v.vtiden

    # ─── Cell metrics ──────────────────────────────────────────────────
    v.cwscale
    v.chscale
    v.worddelimiters

    # ─── Timeouts / latency ────────────────────────────────────────────
    v.doubleclicktimeout
    v.tripleclicktimeout
    v.allowaltscreen
    v.allowwindowops            # vanilla+luke
    (v.minlatency // { default = 2; })  # vanilla ships 2 not 8
    v.maxlatency
    v.blinktimeout
    v.cursorthickness

    # ─── Misc ──────────────────────────────────────────────────────────
    v.bellvolume
    v.termname
    v.tabspaces

    # ─── Color palette (slots: bg=259, fg=258 — note vanilla swap) ─────
    # mkColorsSpec adds xresources by default; the outer `map stripXresources`
    # below drops them again to keep vanilla resources[]-free.
    (mkColorsSpec { bgSlot = 259; fgSlot = 258; defaults = vanillaColors; })

    # ─── Default color indices ─────────────────────────────────────────
    (v.defaultfg // { default = 258; })  # vanilla swap
    (v.defaultbg // { default = 259; })  # vanilla swap
    v.defaultcs
    v.defaultrcs

    # ─── Cursor + geometry ─────────────────────────────────────────────
    v.cursorshape  # default 2 (block) — matches vanilla
    v.cols
    v.rows

    # ─── Mouse cursor ──────────────────────────────────────────────────
    v.mouseshape
    v.mousefg
    v.mousebg
    v.defaultattr

    # ─── Modifier masks ────────────────────────────────────────────────
    v.ignoremod
    v.forcemousemod
  ];

  defaultExtraConfig = builtins.readFile ./_extraConfig/vanilla.c;
}
