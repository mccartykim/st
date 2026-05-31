{ config, lib, pkgs, ... }:

# NixOS module: programs.st-snazzy.*
#
# Conventions follow programs.{vim,neovim} in nixpkgs:
#   - `enable` via lib.mkEnableOption
#   - `package` via lib.mkPackageOption
#   - `finalPackage` as a readOnly derived output (the wrapped/configured result)
#   - No auto-detect helpers — the user configures their font, shell, and
#     fonts.packages directly. The module sticks to one job: install the
#     configured st binary.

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
    environment.systemPackages = [ cfg.finalPackage ];

    programs.st-snazzy.finalPackage = cfg.package.override {
      config = stLib.pickValues cfg.config;
      extraConfig = cfg.config.extraConfig;
    };
  };
}
