{ config, lib, pkgs, ... }:

# NixOS module: programs.st.* (vanilla suckless st, pinned to 0.9.3)

let
  stLib = import ./lib.nix { inherit lib; inherit (pkgs) writeText; };
  fork = stLib.loadFork "vanilla";
  cfg = config.programs.st;
in
{
  options.programs.st = {
    enable = lib.mkEnableOption "vanilla suckless st terminal";

    package = lib.mkPackageOption pkgs "st" { };

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      visible = false;
      description = "Resulting st package with the typed `config` overrides applied.";
    };

    config = stLib.mkOptions {
      inherit (fork) schema defaultExtraConfig;
      extraConfigDescription = ''
        Raw C appended after the typed declarations, replacing the default
        shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] block. Defaults to
        the upstream 0.9.3 hand-written block (preserves stock keybindings).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.finalPackage ];
    programs.st.finalPackage = cfg.package.override {
      config = stLib.pickValues fork.schema cfg.config;
      extraConfig = cfg.config.extraConfig;
    };
  };
}
