{ lib, stdenv, pkg-config, fontconfig, freetype, libX11, libXft, ncurses
, writeText
, _mkConfigDefH ? import ./_mkConfigDefH.nix
}:

# Factory that builds an st-derived package from a schema and source.
#
# Internal symbol. Per-fork wrappers (nix/packages/st-*.nix) call this with
# their source, schema, and default extraConfig. Mirrors the body of the
# previous monolithic default.nix but parameterized by fork.

{ pname
, version
, src
, schema
, defaultExtraConfig
, extraNativeBuildInputs ? [ ]
, extraBuildInputs ? [ ]
, extraPostPatch ? ""
, meta ? { }
, conf ? null          # legacy raw config.def.h string; wins if non-null
, config ? { }         # typed schema overrides
, extraConfig ? null   # raw C; defaults to fork's defaultExtraConfig
, patches ? [ ]
, extraLibs ? [ ]      # back-compat with nixpkgs st convention
}:

let
  generatedConfig =
    if conf != null
    then writeText "config.def.h" conf
    else _mkConfigDefH { inherit lib writeText; } {
      inherit schema;
      values = config;
      extraConfig =
        if extraConfig != null then extraConfig else defaultExtraConfig;
    };
in
stdenv.mkDerivation {
  inherit pname version src;
  inherit patches;

  # Both vanilla and Luke ship `config.h` directly (no separate
  # `config.def.h`); siduck/st uses `config.def.h` like classic suckless.
  # Cover both: copy the generated header to `config.def.h` and, if
  # `config.h` already exists in src, replace it too.
  postPatch = ''
    cp ${generatedConfig} config.def.h
    if [ -f config.h ]; then
      cp ${generatedConfig} config.h
    fi
  '' + lib.optionalString stdenv.isDarwin ''
    substituteInPlace config.mk --replace "-lrt" ""
  '' + extraPostPatch;

  strictDeps = true;

  makeFlags = [ "PKG_CONFIG=${stdenv.cc.targetPrefix}pkg-config" ];

  nativeBuildInputs = [ pkg-config ncurses fontconfig freetype ]
    ++ extraNativeBuildInputs;
  buildInputs = [ libX11 libXft ] ++ extraBuildInputs ++ extraLibs;

  preInstall = ''
    export TERMINFO=$out/share/terminfo
  '';

  installFlags = [ "PREFIX=$(out)" ];

  passthru = {
    inherit generatedConfig;
  };

  meta = {
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "st";
  } // meta;
}
