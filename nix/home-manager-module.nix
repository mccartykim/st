{ config, lib, pkgs, ... }:

# home-manager module: programs.st-snazzy.*
#
# Mirrors `nix/nixos-module.nix` — same option surface, but installs the
# package into `home.packages` instead of `environment.systemPackages`.
# Follows the home-manager `programs.neovim` conventions: enable / package /
# finalPackage; no auto-detect helpers.

let
  stLib = import ./lib.nix { inherit lib; inherit (pkgs) writeText; };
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
      extraConfigDescription = ''
        Raw C appended after the typed declarations, replacing the default
        shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] block. Defaults to
        the upstream-equivalent hand-written block (so omitting this option
        preserves stock keybindings). See `nix/_schema.nix` for the full
        rationale on which arrays are not typed.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.finalPackage ];

    programs.st-snazzy.finalPackage = cfg.package.override {
      config = stLib.pickValues cfg.config;
      extraConfig = cfg.config.extraConfig;
    };
  };
}
