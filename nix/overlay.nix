final: prev:

# Nixpkgs overlay: exposes `st-snazzy` and a helper for the typed config.
#
# Usage:
#   nixpkgs.overlays = [ (import "${st-flake}/nix/overlay.nix") ];
#   environment.systemPackages = [ pkgs.st-snazzy ];
#
# Override with a typed config attrset:
#   pkgs.st-snazzy.override { config = { font = "Iosevka:size=14"; }; }
#
# Or pass a fully-formed config.def.h string (legacy / advanced):
#   pkgs.st-snazzy.override { conf = builtins.readFile ./config.def.h; }
#
# `pkgs.stLibSnazzy` is the public Nix lib (mkConfig, schema, defaults) for
# downstream tooling that wants to build its own config.def.h derivation
# without depending on the package.

let
  source = ../.;
in
{
  st-snazzy = prev.callPackage (source + "/default.nix") { };

  stLibSnazzy = import (source + "/nix/lib.nix") {
    inherit (prev) lib writeText;
  };
}
