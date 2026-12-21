final: prev: {
  fast-fonts = final.callPackage ./fast-fonts {};
  sf-pro = final.callPackage ./sf-pro {};
  georgia-fonts = final.callPackage ./georgia-fonts {};
  jbcustom-nf = final.callPackage ./jbcustom-nf {};
  literata = final.callPackage ./literata {};
  soularr = final.callPackage ./soularr {};

  bibata-cursors = prev.bibata-cursors.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + import ../lib/deduplicate-data.nix {
        directory = "share/icons";
        maxDepth = 3;
        pattern = "./Bibata-*/cursors/*";
      };
  });

  # Karakeep 0.32 uses better-sqlite3 11.3. Remove this override when Karakeep is compatible with Node 24.
  karakeep = prev.karakeep.override {nodejs = final.nodejs_22;};

  # NixOS 26.05's GN predates the tool inputs required by Deno's V8 150.
  deno = final.unstable.deno;

  proxmox-vma = final.callPackage ./proxmox-vma {};
}
