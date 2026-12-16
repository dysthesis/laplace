{
  buildGoModule,
  git,
  jq,
  lib,
  makeWrapper,
  pkgs,
  ...
}: let
  pin = (import ../npins).open-code-review {inherit pkgs;};
in
  buildGoModule {
    pname = "open-code-review";
    version = lib.removePrefix "v" pin.version;
    src = pin.outPath;
    vendorHash = "sha256-u5X+xLh4TGZgn2ZgyMqXZcdquNPxvV7+zpU+RseyR/w=";


    subPackages = ["cmd/opencodereview"];
    env.CGO_ENABLED = "0";
    ldflags = [
      "-s"
      "-w"
      "-X main.Version=${pin.version}"
      "-X main.GitCommit=${builtins.substring 0 7 pin.revision}"
    ];

    nativeBuildInputs = [makeWrapper];
    nativeCheckInputs = [git];
    postInstall = ''
      mv "$out/bin/opencodereview" "$out/bin/ocr"
      wrapProgram "$out/bin/ocr" --prefix PATH : ${lib.makeBinPath [git]}
      makeWrapper "$out/bin/ocr" "$out/bin/ocr-quick" \
        --add-flags "review --effort low --concurrency 2 --max-tokens-budget 100000"
    '';

    doInstallCheck = true;
    nativeInstallCheckInputs = [git jq];
    installCheckPhase = ''
      runHook preInstallCheck
      (
        export HOME="$(mktemp -d)"
        git init --quiet "$HOME/repo"
        printf 'package main\n' > "$HOME/repo/main.go"
        "$out/bin/ocr" --version | grep -F ${lib.escapeShellArg pin.version}
        "$out/bin/ocr-quick" --repo "$HOME/repo" --preview --format json > preview.json
        jq -e '.files[] | select(.path == "main.go" and .will_review)' preview.json
      )
      runHook postInstallCheck
    '';

    meta = {
      description = "AI-assisted code review for Git diffs";
      homepage = "https://open-codereview.ai/";
      license = lib.licenses.asl20;
      mainProgram = "ocr";
    };
  }
