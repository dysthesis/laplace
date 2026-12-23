{lib}: let
  dir = ../system/services;
  recipe = name: let
    r = import (dir + "/${name}/cluster.nix") {inherit lib;};
  in
    # Recipes whose endpoint keys depend on settings override this with a literal list.
    {
      endpointNames = lib.attrNames (r.endpoints {
        instance = throw "endpointNames: endpoint keys depend on instance";
        hosts = throw "endpointNames: endpoint keys depend on hosts";
      });
    }
    // r;
in
  lib.mapAttrs (name: _: recipe name)
  (lib.filterAttrs (name: type: type == "directory" && lib.pathExists (dir + "/${name}/cluster.nix")) (builtins.readDir dir))
