{
  description = "Multi-fork suckless st (vanilla + snazzy + luke) with typed Nix configuration";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  inputs.flake-utils.url = "github:numtide/flake-utils";

  outputs = { self, nixpkgs, flake-utils }:
    let
      overlays.default = import ./nix/overlay.nix;

      nixosModules = {
        vanilla = import ./nix/nixos-module-vanilla.nix;
        snazzy  = import ./nix/nixos-module-snazzy.nix;
        luke    = import ./nix/nixos-module-luke.nix;
        # Back-compat for PR #1 consumers using `nixosModules.default`.
        default = import ./nix/nixos-module-snazzy.nix;
      };

      homeManagerModules = {
        vanilla = import ./nix/home-manager-module-vanilla.nix;
        snazzy  = import ./nix/home-manager-module-snazzy.nix;
        luke    = import ./nix/home-manager-module-luke.nix;
        default = import ./nix/home-manager-module-snazzy.nix;
      };
    in
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        # Apply our overlay to get the three peer packages.
        pkgsWith = pkgs.extend overlays.default;
        stLib = pkgsWith.stLib;
      in
      rec {
        packages = flake-utils.lib.flattenTree {
          # Default = snazzy (this repo).
          default = pkgsWith.st-snazzy;
          st = pkgsWith.st;
          st-snazzy = pkgsWith.st-snazzy;
          st-luke = pkgsWith.st-luke;

          # Example of the typed-config consumer surface.
          st-snazzy-configured = pkgsWith.st-snazzy.override {
            config = {
              font = "JetBrainsMono Nerd Font :pixelsize=14:antialias=true:autohint=true";
            };
          };

          # Generated default config.def.h for each fork (handy for diffing
          # against upstream).
          configDefH-vanilla =
            let f = stLib.loadFork "vanilla"; in
            stLib.mkConfig { inherit (f) schema defaultExtraConfig; };
          configDefH-snazzy =
            let f = stLib.loadFork "snazzy"; in
            stLib.mkConfig { inherit (f) schema defaultExtraConfig; };
          configDefH-luke =
            let f = stLib.loadFork "luke"; in
            stLib.mkConfig { inherit (f) schema defaultExtraConfig; };
        };

        # Per-fork VM render tests. Same harness; different package.
        checks = {
          terminal-vanilla = import ./nix/tests/terminal.nix {
            inherit pkgs;
            stPackage = pkgsWith.st;
          };
          terminal-snazzy = import ./nix/tests/terminal.nix {
            inherit pkgs;
            stPackage = pkgsWith.st-snazzy;
          };
          terminal-luke = import ./nix/tests/terminal.nix {
            inherit pkgs;
            stPackage = pkgsWith.st-luke;
          };
        };

        apps = {
          default = flake-utils.lib.mkApp {
            drv = packages.st-snazzy;
            exePath = "/bin/st";
          };
          st = flake-utils.lib.mkApp { drv = packages.st; exePath = "/bin/st"; };
          st-snazzy = flake-utils.lib.mkApp { drv = packages.st-snazzy; exePath = "/bin/st"; };
          st-luke = flake-utils.lib.mkApp { drv = packages.st-luke; exePath = "/bin/st"; };
        };

        devShells.default = pkgs.mkShell {
          name = "st-multi-fork";
          packages = with pkgs; [
            pkg-config
            xorg.libX11
            xorg.libXft
            fontconfig
            harfbuzz
            gd
            glib
          ];
        };
      }) // {
      inherit overlays nixosModules homeManagerModules;
    };
}
