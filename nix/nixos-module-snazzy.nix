{ config, lib, pkgs, ... }:

# NixOS module: programs.st-snazzy.* (siduck/st fork — this repo)
#
# Conventions follow programs.{vim,neovim} in nixpkgs:
#   enable / package / finalPackage / config — no auto-detect helpers.

let
  stLib = import ./lib.nix { inherit lib; inherit (pkgs) writeText; };
  fork = stLib.loadFork "snazzy";
  cfg = config.programs.st-snazzy;
in
{
  options.programs.st-snazzy = {
    enable = lib.mkEnableOption "the st-snazzy terminal emulator (siduck/st fork)";

    package = lib.mkPackageOption pkgs "st-snazzy" { };

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      visible = false;
      description = "Resulting st-snazzy package with the typed `config` overrides applied.";
    };

    config = stLib.mkOptions {
      inherit (fork) schema defaultExtraConfig;
      extraConfigDescription = ''
        Raw C appended after the typed declarations, replacing the default
        shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] block. Defaults to
        the upstream-equivalent hand-written block (so omitting this option
        preserves stock keybindings).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.finalPackage ];
    programs.st-snazzy.finalPackage = cfg.package.override {
      config = stLib.pickValues fork.schema cfg.config;
      extraConfig = cfg.config.extraConfig;
    };
  };
}
