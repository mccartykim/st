{
  description = "snazzy terminal (suckless + lightweight)";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  inputs.flake-utils.url = "github:numtide/flake-utils";

  outputs = { self, nixpkgs, flake-utils }:
    let
      # System-independent outputs (overlays, modules) live outside
      # eachDefaultSystem so they're available across all systems.
      overlays.default = import ./nix/overlay.nix;
      nixosModules.default = import ./nix/nixos-module.nix;
      homeManagerModules.default = import ./nix/home-manager-module.nix;
    in
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        stLib = import ./nix/lib.nix { inherit (pkgs) lib writeText; };
      in
      rec {
        packages = flake-utils.lib.flattenTree {
          st-snazzy = pkgs.callPackage ./default.nix { };
          # Example of the typed-config consumer surface: identical defaults
          # but with the font swapped to demonstrate the override path.
          st-snazzy-configured = pkgs.callPackage ./default.nix {
            config = {
              font = "JetBrainsMono Nerd Font :pixelsize=14:antialias=true:autohint=true";
            };
          };
          # The generated default config.def.h, exposed so reviewers can
          # diff it against the hand-written source:
          #   diff -bw <(nix eval --raw .#defaultConfigDefH) ./config.def.h
          defaultConfigDefH = stLib.mkConfig { };
        };
        defaultPackage = packages.st-snazzy;
        # `nix flake check` runs everything in `checks.${system}`; we put
        # the VM render test here so version bumps catch breakage.
        checks = {
          terminal = import ./nix/tests/terminal.nix {
            inherit pkgs;
            stPackage = packages.st-snazzy;
          };
        };
        apps.st-snazzy = flake-utils.lib.mkApp {
          drv = packages.st-snazzy;
          exePath = "/bin/st";
        };
        apps.default = apps.st-snazzy;
        defaultApp = apps.st-snazzy;
        devShell = pkgs.mkShell rec {
          name = "st-snazzy";
          packages = with pkgs; [
            pkgconfig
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
