{
  lib,
  pkgs,
  rustPlatform,
  sqlite,
  ...
}: let
  pin = (import ../npins).bmm {inherit pkgs;};
in
  rustPlatform.buildRustPackage {
    pname = "bmm";
    version = lib.removePrefix "v" pin.version;
    src = pin.outPath;
    cargoHash = "sha256-+o8bYi4Pe9zwiDBUMllpF+my7gp3iLX0+DntFtN7PoI=";
    buildInputs = [sqlite];
    doCheck = false;
  }
