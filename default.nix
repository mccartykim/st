{ lib, stdenv, fetchurl, pkg-config, fontconfig, freetype, libX11, libXft
, harfbuzz, gd, glib, ncurses, writeText
# Legacy: pass a raw config.def.h string. When non-null, wins over `config`.
, conf ? null
# Typed declarative config — attrset matching the schema in nix/_schema.nix.
# Sparse: only set the options you want to override; everything else falls
# back to the schema defaults (which reproduce upstream config.def.h).
, config ? { }
# Raw C appended after the typed declarations, replacing the default
# shortcuts[]/key[]/mshortcuts[]/mkeys[]/selmasks[] block. Defaults to the
# upstream-equivalent hand-written block.
, extraConfig ? null
, patches ? [ ]
, extraLibs ? [ ] }:

let
  stLib = import ./nix/lib.nix { inherit lib writeText; };

  # The schema-generated default config.def.h reproduces upstream behavior
  # byte-for-byte (modulo whitespace/comment formatting). Exposed as a
  # passthru attr so callers can compare it against the hand-written source.
  generatedConfig =
    if conf != null
    then writeText "config.def.h" conf
    else stLib.mkConfig {
      values = config;
      extraConfig =
        if extraConfig != null then extraConfig else stLib.defaultExtraConfig;
    };
in
stdenv.mkDerivation rec {
  pname = "st-snazzy";
  version = "0.8.5";

  src = ./.;
  inherit patches;

  postPatch = ''
    cp ${generatedConfig} config.def.h
  '' + lib.optionalString stdenv.isDarwin ''
    substituteInPlace config.mk --replace "-lrt" ""
  '';

  strictDeps = true;

  makeFlags = [ "PKG_CONFIG=${stdenv.cc.targetPrefix}pkg-config" ];

  nativeBuildInputs = [ pkg-config ncurses fontconfig freetype ];
  buildInputs = [ libX11 libXft harfbuzz gd glib ] ++ extraLibs;

  preInstall = ''
    export TERMINFO=$out/share/terminfo
  '';

  installFlags = [ "PREFIX=$(out)" ];

  passthru = {
    # Expose the generated config.def.h derivation so consumers (and the
    # flake-level `defaultConfigDefH` output) can inspect / diff it.
    inherit generatedConfig;
    # Re-export the public Nix lib for downstream tooling.
    stLib = stLib;
    # VM-based render test lives at `flake.checks.${system}.terminal` —
    # it can't be defined here because importing nixpkgs' testing-python.nix
    # requires a `pkgs` instance, which callPackage doesn't provide.
  };

  meta = with lib; {
    homepage = "https://github.com/siduck/st";
    description = "snazzy terminal (suckless + lightweight)";
    license = licenses.mit;
    maintainers = with maintainers; [ sioodmy ];
    platforms = platforms.unix;
  };
}
