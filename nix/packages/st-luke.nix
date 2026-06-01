{ lib, callPackage, fetchFromGitHub, harfbuzz
, conf ? null, config ? { }, extraConfig ? null
, patches ? [ ], extraLibs ? [ ] }:

# LukeSmithxyz/st — master-tracking, rev-pinned for reproducibility.
#
# Luke's repo ships `config.h` directly (no separate config.def.h). The
# factory's postPatch handles both filenames so the generator's output
# replaces whichever exists.

let
  schemaModule = import ../_schema-luke.nix { inherit lib; };
in
callPackage ../_mkStPackage.nix { } {
  pname = "st-luke";
  version = "unstable-2026-04-10";  # pushed_at from gh api repo info
  src = fetchFromGitHub {
    owner = "LukeSmithxyz";
    repo = "st";
    rev = "48b8ee6e181643800fe83353ec554f503020a8fa";  # master HEAD at PR creation
    hash = "sha256-XFf48+6I3IHcRKGHRJIJb9u2sTKWyuWTb5lN+BILYYc=";
  };
  inherit (schemaModule) schema defaultExtraConfig;
  inherit conf config extraConfig patches extraLibs;
  # Luke's ligatures patch requires harfbuzz.
  extraBuildInputs = [ harfbuzz ];
  meta = {
    description = "Luke Smith's fork of st (vim bindings, Xresource compatibility)";
    homepage = "https://github.com/LukeSmithxyz/st";
  };
}
