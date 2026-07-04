final: prev:

# Nixpkgs overlay: exposes three peer st packages, all schema-driven, and
# the public stLib helper.
#
# Usage:
#   nixpkgs.overlays = [ st-flake.overlays.default ];
#   environment.systemPackages = [ pkgs.st pkgs.st-snazzy pkgs.st-luke ];
#
# Override with typed config:
#   pkgs.st-snazzy.override { config = { font = "Iosevka:size=14"; alpha = 0.9; }; }
#
# Or with a fully-formed config.def.h string (legacy / advanced):
#   pkgs.st.override { conf = builtins.readFile ./my-config.def.h; }
#
# Each package shadows whatever nixpkgs ships (vanilla st, st-snazzy,
# lukesmithxyz-st) with the schema-enabled version. The schema generator
# is fork-agnostic — `pkgs.stLib` provides `mkConfig`, `loadFork`, etc.
# for downstream tooling.

let
  source = ../.;
in
{
  st = prev.callPackage (source + "/nix/packages/st-vanilla.nix") { };
  st-snazzy = prev.callPackage (source + "/nix/packages/st-snazzy.nix") { };
  st-luke = prev.callPackage (source + "/nix/packages/st-luke.nix") { };

  stLib = import (source + "/nix/lib.nix") {
    inherit (prev) lib writeText;
  };
}
