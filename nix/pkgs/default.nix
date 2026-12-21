final: prev: {
  fast-fonts = final.callPackage ./fast-fonts {};
  sf-pro = final.callPackage ./sf-pro {};
  georgia-fonts = final.callPackage ./georgia-fonts {};
  jbcustom-nf = final.callPackage ./jbcustom-nf {};
  literata = final.callPackage ./literata {};
  soularr = final.callPackage ./soularr {};

  # Hard links still serialize each cursor separately in a NAR.
  bibata-cursors = prev.bibata-cursors.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + ''
        (
          set -o pipefail
          cd "$out/share/icons"
          previous=""
          find . -maxdepth 3 -path './Bibata-*/cursors/*' -type f ! -perm /111 -print0 |
            xargs -0 -r sha256sum -z | LC_ALL=C sort -z |
            while IFS= read -r -d "" entry; do
              hash="''${entry%% *}"
              cursor="''${entry#*  }"
              if [[ $hash == "$previous" ]] && cmp -s "$original" "$cursor"; then
                ln -srfT "$original" "$cursor"
              else
                previous=$hash
                original=$cursor
              fi
            done
        )
      '';
  });

  # Karakeep 0.32 uses better-sqlite3 11.3. Remove this override when Karakeep is compatible with Node 24.
  karakeep = prev.karakeep.override {nodejs = final.nodejs_22;};

  # NixOS 26.05's GN predates the tool inputs required by Deno's V8 150.
  deno = final.unstable.deno;

  proxmox-vma = final.callPackage ./proxmox-vma {};
}
