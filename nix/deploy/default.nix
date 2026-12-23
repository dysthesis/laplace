# LAN deployment does not use application DNS or tailnet policy.
{
  inputs,
  lib,
  nodeModules,
  cluster,
  ...
}: let
  hosts = lib.filterAttrs (_: h: h.deployment != null) cluster.hosts;
  forNodes = f: lib.mapAttrs (name: host: f host nodeModules.${name}) hosts;
in
  builtins.deepSeq cluster ({
      meta = {
        nixpkgs = import inputs.nixpkgs.outPath {system = "x86_64-linux";};
        nodeNixpkgs = forNodes (_: node: import inputs.nixpkgs.outPath {inherit (node) system;});
        # Keep Colmena's name and nodes arguments separate from module arguments.
        nodeSpecialArgs = forNodes (_: node: node.specialArgs);
      };
    }
    // forNodes (host: node: {
      imports = node.modules;
      deployment = host.deployment // {tags = [host.role];};
    }))
