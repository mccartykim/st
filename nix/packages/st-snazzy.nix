{ lib, callPackage, harfbuzz, gd, glib
, conf ? null, config ? { }, extraConfig ? null
, patches ? [ ], extraLibs ? [ ] }:

# siduck/st (st-snazzy) — this repo's source.

let
  schemaModule = import ../_schema-snazzy.nix { inherit lib; };
in
callPackage ../_mkStPackage.nix { } {
  pname = "st-snazzy";
  version = "0.8.5";
  src = ../../.;  # the repo itself
  inherit (schemaModule) schema defaultExtraConfig;
  inherit conf config extraConfig patches extraLibs;
  # snazzy patches (ligatures, alpha) need harfbuzz + gd + glib.
  extraBuildInputs = [ harfbuzz gd glib ];
  meta = {
    description = "Snazzy terminal (siduck/st fork; suckless + lightweight)";
    homepage = "https://github.com/siduck/st";
  };
}
