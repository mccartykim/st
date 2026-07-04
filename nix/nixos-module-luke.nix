{ config, lib, pkgs, ... }:

# NixOS module: programs.st-luke.* (LukeSmithxyz/st fork)

let
  stLib = import ./lib.nix { inherit lib; inherit (pkgs) writeText; };
  fork = stLib.loadFork "luke";
  cfg = config.programs.st-luke;
in
{
  options.programs.st-luke = {
    enable = lib.mkEnableOption "Luke Smith's fork of st";

    package = lib.mkPackageOption pkgs "st-luke" { };

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      visible = false;
      description = "Resulting st-luke package with the typed `config` overrides applied.";
    };

    config = stLib.mkOptions {
      inherit (fork) schema defaultExtraConfig;
      extraConfigDescription = ''
        Raw C appended after the typed declarations, replacing the default
        shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] block. Defaults to
        the upstream-equivalent hand-written block.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.finalPackage ];
    programs.st-luke.finalPackage = cfg.package.override {
      config = stLib.pickValues fork.schema cfg.config;
      extraConfig = cfg.config.extraConfig;
    };
  };
}
