{ callPackage, conf ? null, config ? { }, extraConfig ? null
, patches ? [ ], extraLibs ? [ ] }:

# Back-compat thin wrapper around `nix/packages/st-snazzy.nix`.
# Direct `pkgs.callPackage ./.` calls resolve to st-snazzy (this repo).
# Vanilla and Luke variants are at nix/packages/st-{vanilla,luke}.nix.

callPackage ./nix/packages/st-snazzy.nix {
  inherit conf config extraConfig patches extraLibs;
}
