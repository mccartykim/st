{ lib, writeText }:

# Public boundary for the st-snazzy Nix configuration surface.
#
# Everything reachable from outside this directory imports this file.
# `_mkConfigDefH.nix` and `_schema.nix` are internal (`_` prefix) — they may
# change shape between releases. The names below are stable.

let
  schemaModule = import ./_schema.nix { inherit lib; };

  inherit (schemaModule) schema defaultColors emitters defaultExtraConfig;

  # mkConfig: build a config.def.h derivation from a user values attrset.
  # The default `extraConfig` is the verbatim hand-written block of
  # shortcuts[]/key[]/etc. — see `_schema.nix` for the rationale.
  mkConfig =
    { values ? { }
    , extraConfig ? defaultExtraConfig
    , extraTrailing ? ""
    }:
    import ./_mkConfigDefH.nix { inherit lib writeText; } {
      inherit schema values extraConfig extraTrailing;
    };

in
{
  inherit schema defaultColors emitters defaultExtraConfig mkConfig;

  # Module option definitions, derived from the schema. Imported by both
  # nix/nixos-module.nix and nix/home-manager-module.nix so the two modules
  # expose an identical surface.
  mkOptions = { extraConfigDescription }:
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

  # Extract the values attrset (excluding extraConfig) from a module config
  # for passing into mkConfig.values.
  pickValues = cfgConfig:
    let
      names = map (s: s.name) schema;
    in lib.genAttrs names (n: cfgConfig.${n});
}
