{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.laplace.services.immich;
in {
  options.laplace.services.immich =
    {
      enable = lib.mkEnableOption "Immich self-hosted photo and video backup";
      postgresqlPersistenceRoot = lib.mkOption {
        type = lib.types.path;
        default = config.services.postgresql.dataDir;
        description = "Provider persistence boundary; the recipe avoids a nested mount when sharing local PostgreSQL.";
      };
    }
    // import ./settings.nix {inherit lib;};

  config = mkIf cfg.enable {
    # Bind to the trusted tailnet interface without an open firewall port.
    assertions = [
      {
        assertion = config.laplace.services.tailscale.enable;
        message = "laplace.services.immich binds to the tailnet; enable laplace.services.tailscale on this host.";
      }
    ];

    # Machine learning models are too large for small tmpfs roots. Keep the cache on disk.
    mnemosyne.dirs = [
      cfg.mediaLocation
      cfg.postgresqlPersistenceRoot
      "/var/cache/immich"
    ];
    # Redis job-queue snapshots; reset at boot as before.
    mnemosyne.volatileDirs = lib.optional config.services.immich.redis.enable "/var/lib/redis-immich";

    # Keep stock shared_buffers for vector search; only trim autovacuum.
    services.postgresql.settings = {
      autovacuum_max_workers = lib.mkDefault 1;
      autovacuum_work_mem = lib.mkDefault "32MB";
    };

    # Pin UID and GID so persisted media ownership survives root resets.
    users.users.immich.uid = 997;
    users.groups.immich.gid = 997;

    services.immich = {
      enable = true;
      package = pkgs.unstable.immich;
      inherit (cfg) mediaLocation port;
      host = cfg.listenAddress;
      openFirewall = false;
      # Local PostgreSQL uses peer authentication. The web interface controls application settings.
    };
  };
}
