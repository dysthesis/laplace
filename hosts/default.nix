{
  inputs,
  self,
  lib,
  cluster,
  ...
}: rec {
  nixosConfigurations = builtins.mapAttrs (_: lib.nixosSystem) nodeModules;

  # Colmena and nixosConfigurations use the same modules and arguments.
  nodeModules =
    builtins.mapAttrs (hostname: host: {
      inherit (host) system;
      specialArgs = {
        inherit self inputs lib;
        cluster = cluster.manifest;
      };
      modules = [
        ({modulesPath, ...}: {
          networking.hostName = hostname;
          nixpkgs.hostPlatform = lib.mkDefault host.system;
          documentation.man.enable = true;
          programs.nix-index-database.comma.enable = true;
          nixpkgs.overlays = [
            self.overlays.linux-hardened
            (import ../nix/pkgs)
            (import ../nix/overlays/unstable.nix inputs)
            (import ../nix/overlays/nix-output-monitor.nix)
            inputs.nix-minecraft.overlay
            (import ../nix/overlays/stc-timeout.nix)
          ];
          imports = [
            # The hardened.nix profile causes Wi-Fi failures.
            "${modulesPath}/profiles/minimal.nix"
            ./${hostname}
            (cluster.hostModule hostname)
            ../system
            ../modules
            ../user
            inputs.disko.nixosModules.disko
            inputs.nix-index-database.nixosModules.nix-index
          ];
        })
      ];
    })
    cluster.manifest.hosts;
}
