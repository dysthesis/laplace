{lib}: let
  common = import ../service-common.nix {inherit lib;};
  state = "/var/lib/calibre-web-automated";
  root = "/srv/books";
in {
  settings = {inherit (common) domain;};
  endpoints = {instance, ...}: {
    inherit (common.webEndpoints instance) https;
    app = {
      inherit (instance) host;
      protocol = "tcp";
      port = 8083;
      listenAddress = "127.0.0.1";
      scope = "loopback";
    };
  };
  resources = _: [
    {
      kind = "path";
      value = state;
    }
    {
      kind = "path";
      value = root;
      shared = "books";
    }
  ];
  validate = common.validate "books";
  activation = [["virtualisation" "oci-containers" "containers" "books" "autoStart"]];
  project = {
    instance,
    hostName,
    cluster,
  }: {
    config,
    pkgs,
    ...
  }: let
    inherit (cluster.endpoints.books) app https;
  in
    lib.optionalAttrs (hostName == instance.host) {
      assertions = [
        {
          assertion = config.networking.firewall.enable && !config.laplace.services.caddy.openFirewall && config.laplace.services.caddy.cloudflare.enable;
          message = "books requires tailnet-only Caddy with DNS-01 TLS";
        }
      ];
      users.groups.books = {};
      users.users.books = {
        isSystemUser = true;
        group = "books";
      };
      mnemosyne.dirs = [state root];
      laplace.docker.enable = true;
      virtualisation.oci-containers.containers.books = {
        image = "docker.io/crocodilestick/calibre-web-automated:v4.0.8@sha256:5e00373854247750cc3e4479b492ae09293ff5e06ed10177f226634d97888679";
        ports = ["${common.dial "127.0.0.1" app}:8083"];
        environmentFiles = ["/run/books/identity.env"];
        volumes = [
          "${state}:/config"
          "${root}/library:/calibre-library"
          "${root}/ingest:/cwa-book-ingest"
        ];
      };
      systemd.services.podman-books = {
        unitConfig.RequiresMountsFor = [state root];
        serviceConfig.RuntimeDirectory = "books";
        path = [pkgs.coreutils];
        preStart = lib.mkBefore ''
          install -d -m 0700 -o books -g books ${state} ${root}/{library,ingest}
          printf 'PUID=%s\nPGID=%s\n' "$(id -u books)" "$(id -g books)" > /run/books/identity.env
        '';
      };
      laplace.services.caddy.enable = true;
      services.caddy.virtualHosts.${https.domain} = {
        logFormat = null;
        extraConfig = ''
          tls {
            dns cloudflare {env.CF_API_TOKEN}
            resolvers ${lib.concatStringsSep " " config.networking.nameservers}
            propagation_delay 60s
            propagation_timeout -1
          }
          route {
            ${common.denyOtherHTTPSClients cluster "books"}
            reverse_proxy ${common.dial "127.0.0.1" app}
          }
        '';
      };
    };
}
