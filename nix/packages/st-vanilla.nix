{ lib, callPackage, fetchurl
, conf ? null, config ? { }, extraConfig ? null
, patches ? [ ], extraLibs ? [ ] }:

# Vanilla suckless st, pinned to 0.9.3 release tarball.

let
  schemaModule = import ../_schema-vanilla.nix { inherit lib; };
in
callPackage ../_mkStPackage.nix { } {
  pname = "st";
  version = "0.9.3";
  src = fetchurl {
    url = "https://dl.suckless.org/st/st-0.9.3.tar.gz";
    sha256 = "16v4dsjrsh5jwah38ygg8808zc536szwxj1qxm6kswgdrnmzxncy";
  };
  inherit (schemaModule) schema defaultExtraConfig;
  inherit conf config extraConfig patches extraLibs;
  meta = {
    description = "Vanilla suckless simple terminal (st), pinned to 0.9.3";
    homepage = "https://st.suckless.org/";
  };
}
