{lib}: let
  common = import ../service-common.nix {inherit lib;};
  stateDir = "/var/lib/suwayomi-server";
  archiveDir = "/srv/manga";
  endpoints = {instance, ...}: {
    app = {
      inherit (instance) host;
      protocol = "tcp";
      port = 4567;
      listenAddress = "127.0.0.1";
      scope = "loopback";
    };
    https = {
      inherit (instance) host;
      inherit (instance.settings) domain;
      protocol = "tcp";
      port = 443;
      listenAddress = "0.0.0.0";
      scope = "tailnet";
      publishDNS = true;
      shared = "caddy";
    };
  };
in {
  inherit endpoints;
  settings = {inherit (common) domain;};
  endpointNames = ["app" "https"];
  resources = _:
    map (value: {
      kind = "path";
      inherit value;
    }) [stateDir archiveDir];
  validate = common.validate "suwayomi";
  activation = [["services" "suwayomi-server" "enable"]];
  project = {
    instance,
    hostName,
    cluster,
  }: {
    config,
    pkgs,
    ...
  }: let
    inherit (cluster.endpoints.suwayomi) app https;
    # The nixpkgs 2.1 package cannot read current protobuf extension stores.
    version = "2.4.2373";
  in
    lib.optionalAttrs (hostName == instance.host) {
      assertions = [
        {
          assertion = config.networking.firewall.enable && !config.laplace.services.caddy.openFirewall && config.laplace.services.caddy.cloudflare.enable;
          message = "suwayomi requires a tailnet-only Caddy with DNS-01 TLS";
        }
      ];

      services.suwayomi-server = {
        enable = true;
        openFirewall = false;
        dataDir = stateDir;
        package = pkgs.suwayomi-server.overrideAttrs (_: {
          inherit version;
          src = pkgs.fetchurl {
            url = "https://github.com/Suwayomi/Suwayomi-Server/releases/download/v${version}/Suwayomi-Server-v${version}.jar";
            sha256 = "dd05d523cc785b7acf90c9feac0bc84c53d5fb3af5ab2a33653646e2076e5217";
          };
        });
        settings.server = {
          ip = app.listenAddress;
          inherit (app) port;
          # Tailnet grants admit owner devices and reader nodes to this single-user library.
          authMode = "none";
          webUIChannel = "bundled";
          downloadsPath = archiveDir;
          downloadAsCbz = true;
          extensionStores = ["https://github.com/keiyoushi/extensions/raw/repo/index.pb"];
          maxSourcesInParallel = 1;
          autoDownloadNewChapters = false;
          opdsMarkAsReadOnDownload = false;
        };
      };

      # StateDirectory is service-owned. Do not use root tmpfiles below it.
      systemd.tmpfiles.settings."10-suwayomi-server" = lib.mkForce {};
      systemd.tmpfiles.settings."10-suwayomi".${archiveDir}.d = {
        inherit (config.services.suwayomi-server) user group;
        mode = "0700";
      };
      systemd.services.suwayomi-server = {
        unitConfig.RequiresMountsFor = [stateDir archiveDir];
        serviceConfig = {
          # A live switch can mount new state paths after the global tmpfiles pass.
          ExecStartPre = [
            "+${pkgs.systemd}/bin/systemd-tmpfiles --create 10-suwayomi.conf"
            "${pkgs.coreutils}/bin/mkdir -p ${stateDir}/.local/share/Tachidesk"
          ];
          StateDirectoryMode = "0700";
          UMask = "0077";
        };
      };
      mnemosyne.dirs = [stateDir archiveDir];

      services.caddy.virtualHosts.${https.domain} = {
        logFormat = null;
        extraConfig = ''
          tls {
            dns cloudflare {env.CF_API_TOKEN}
            # Use Apollo's working DNS-01 path; let ACME check propagation.
            resolvers ${lib.concatStringsSep " " config.networking.nameservers}
            propagation_delay 60s
            propagation_timeout -1
          }
          route {
            ${common.denyOtherHTTPSClients cluster "suwayomi"}
            reverse_proxy ${common.dial "127.0.0.1" app}
          }
        '';
      };
    };
}
