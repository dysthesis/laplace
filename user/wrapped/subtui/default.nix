{
  lib,
  pkgs,
  buildGoModule,
  versionCheckHook,
}: let
  pin = (import ../npins).subtui {inherit pkgs;};
in
  buildGoModule (finalAttrs: {
    pname = "subtui";
    src = pin.outPath;
    inherit (pin) version;

    vendorHash = "sha256-ZI6K3EupgqPvE1ixd7VpJ9cvND0rwcrvRcPfbdjjK+U=";

    nativeBuildInputs = [pkgs.makeWrapper];

    ldflags = [
      "-s"
      "-w"
      "-X main.version=${finalAttrs.version}"
      "-X main.commit=${pin.revision}"
    ];

    postInstall = ''
      mv $out/bin/SubTUI $out/bin/subtui
    '';

    postFixup = ''
      wrapProgram $out/bin/subtui \
        --prefix PATH : ${lib.makeBinPath [pkgs.mpv-unwrapped]}
    '';

    nativeInstallCheckInputs = [versionCheckHook];
    versionCheckProgramArg = "-v";
    doInstallCheck = true;

    meta = {
      description = "Lightweight Subsonic TUI music player with scrobbling support";
      homepage = "https://github.com/MattiaPun/SubTUI";
      license = lib.licenses.mit;
      mainProgram = "subtui";
    };
  })
