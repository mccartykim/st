{ lib, writeText }:

# Public boundary for the multi-fork st Nix configuration surface.
#
# Internal files (`_`-prefixed) may change shape between releases. This file
# is stable.
#
# Usage from per-fork modules / packages:
#
#   stLib = import ./lib.nix { inherit lib writeText; };
#   schema = (import ./_schema-snazzy.nix { inherit lib; }).schema;
#   ...
#
# `loadFork` is a convenience that bundles the per-fork schema + extraConfig.

let
  loadFork = fork:
    import (./. + "/_schema-${fork}.nix") { inherit lib; };
in
{
  inherit loadFork;

  # mkConfig: build a config.def.h derivation from a values attrset.
  mkConfig =
    { schema
    , defaultExtraConfig
    , values ? { }
    , extraConfig ? null
    , extraTrailing ? ""
    }:
    import ./_mkConfigDefH.nix { inherit lib writeText; } {
      inherit schema values extraTrailing;
      extraConfig =
        if extraConfig != null then extraConfig else defaultExtraConfig;
    };

  # mkOptions: produce the `programs.<fork>.config.*` option attrset for a
  # NixOS or home-manager module, derived from the fork's schema.
  mkOptions =
    { schema
    , defaultExtraConfig
    , extraConfigDescription
    }:
    let
      scalarOptions = lib.listToAttrs (map (s: {
        name = s.name;
        value = lib.mkOption {
          type = s.type;
          default = s.default;
          description = s.description;
        };
      }) schema);
    in scalarOptions // {
      extraConfig = lib.mkOption {
        type = lib.types.lines;
        default = defaultExtraConfig;
        description = extraConfigDescription;
      };
    };

  # Pull `values` (the typed scalars only, no extraConfig) out of a module's
  # `config.*` attrset for passing into mkConfig.values.
  pickValues = schema: cfgConfig:
    let names = map (s: s.name) schema;
    in lib.genAttrs names (n: cfgConfig.${n});
}
