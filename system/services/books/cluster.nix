{lib}: let
  common = import ../service-common.nix {inherit lib;};
  state = "/var/lib/calibre-web-automated";
  shelfmarkState = "/var/lib/shelfmark";
  root = "/srv/books";
  dirs = [state shelfmarkState root "/var/lib/audiobookshelf"];
in {
  settings = {inherit (common) domain;};
  endpoints = {instance, ...}: let
    local = port: {
      inherit port;
      inherit (instance) host;
      protocol = "tcp";
      listenAddress = "127.0.0.1";
      scope = "loopback";
    };
  in {
    inherit (common.webEndpoints instance) https;
    app = local 8083;
    shelfmark = local 8084;
    audio = local 13378;
  };
  resources = _:
    map (value: {
      kind = "path";
      inherit value;
    })
    dirs;
  validate = common.validate "books";
  activation = [["services" "audiobookshelf" "enable"]] ++ map (name: ["virtualisation" "oci-containers" "containers" name "autoStart"]) ["books" "shelfmark"];
  project = {
    instance,
    hostName,
    cluster,
  }: {
    config,
    pkgs,
    ...
  }: let
    inherit (cluster.endpoints.books) app shelfmark audio https;
    torrents = config.services.transmission.settings;
    prowlarr = config.services.prowlarr.settings.server;
    soulseek = config.services.slskd.settings.directories;
    slskd = config.services.slskd.settings.web;
    owners = lib.filter (node: builtins.elem "owner-device" node.tags) (lib.attrValues cluster.nodes);
    ownerIPs = lib.concatMap (node: [node.ip node.ip6]) owners;
    prepare = name: dir: {
      unitConfig.RequiresMountsFor = [dir root];
      serviceConfig.RuntimeDirectory = name;
      path = [pkgs.coreutils];
      preStart = lib.mkBefore ''
        install -d -m 0700 -o books -g books ${dir} ${root}/library ${root}/ingest
        printf 'PUID=%s\nPGID=%s\n' "$(id -u books)" "$(id -g books)" > /run/${name}/identity.env
      '';
    };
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
      mnemosyne.dirs = dirs;
      services.audiobookshelf = {
        enable = true;
        host = audio.listenAddress;
        inherit (audio) port;
      };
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
      virtualisation.oci-containers.containers.shelfmark = {
        image = "ghcr.io/calibrain/shelfmark:v1.9.1@sha256:6dfa08d02fa72876f3420d39ab482dbe9613a09998d00048dd9ae26b5a297267";
        # Transmission and the slskd API key only accept loopback clients.
        extraOptions = ["--network=host"];
        environmentFiles = ["/run/shelfmark/identity.env" "/run/shelfmark/sources.env"];
        volumes = [
          "${shelfmarkState}:/config"
          "${root}/library:/calibre-library:ro"
          "${root}/ingest:/books"
          "${root}/audio:/audiobooks"
          "${torrents.download-dir}:${torrents.download-dir}:ro"
          "${soulseek.downloads}:${soulseek.downloads}:ro"
        ];
        environment = {
          FLASK_HOST = shelfmark.listenAddress;
          FLASK_PORT = toString shelfmark.port;
          URL_BASE = "/shelfmark";
          ABB_ENABLED = "true";
          ABB_HOSTNAME = "audiobookbay.lu";
          PROWLARR_ENABLED = "true";
          PROWLARR_URL = "http://127.0.0.1:${toString prowlarr.port}${prowlarr.urlbase}";
          PROWLARR_AUTO_EXPAND = "true";
          PROWLARR_TORRENT_CLIENT = "transmission";
          SLSKD_ENABLED = "true";
          SLSKD_URL = "http://127.0.0.1:${toString slskd.port}${slskd.url_base}";
          SLSKD_DOWNLOAD_PATH = soulseek.downloads;
          # Per-request folders require slskd >= 0.26.
          SLSKD_ISOLATE_DOWNLOADS = "false";
          SLSKD_REMOVE_COMPLETED = "false";
          TRANSMISSION_URL = "http://127.0.0.1:${toString torrents.rpc-port}";
          TRANSMISSION_CATEGORY_AUDIOBOOK = "audiobooks";
          HARDLINK_TORRENTS_AUDIOBOOK = "false";
          DESTINATION_AUDIOBOOK = "/audiobooks";
          FILE_ORGANIZATION_AUDIOBOOK = "organize";
          AUDIOBOOK_LIBRARY_URL = "https://${https.domain}/audiobookshelf/";
          ONBOARDING = "false";
          OPENLIBRARY_ENABLED = "true";
          DNB_ENABLED = "true";
          MOLY_ENABLED = "true";
          DATABAZEKNIH_ENABLED = "true";
          LIBRARY_CHECK_CALIBRE_ENABLED = "true";
          SUPPORTED_FORMATS = "epub,pdf";
          DIRECT_DOWNLOAD_ENABLED = "true";
          OCEANOFPDF_MIRROR_URLS = "https://oceanofpdf.com";
          USING_EXTERNAL_BYPASSER = "true";
          EXT_BYPASSER_URL = "http://127.0.0.1:${toString config.services.flaresolverr.port}";
          LIBGEN_SEARCH_ENABLED = "true";
          IRC_SERVER = "irc.irchighway.net";
          IRC_CHANNEL = "ebooks";
          IRC_SEARCH_BOT = "search";
          IRC_NICK = "rill7p4x";
        };
      };
      systemd = {
        tmpfiles.rules = ["d ${root}/audio 2750 books audiobookshelf -"];
        services = {
          audiobookshelf.unitConfig.RequiresMountsFor = [root];
          podman-books = prepare "books" state;
          podman-shelfmark = lib.mkMerge [
            (prepare "shelfmark" shelfmarkState)
            {
              requires = ["transmission-setup.service" "slskd-prepare.service"];
              after = ["transmission-setup.service" "slskd-prepare.service" "prowlarr.service"];
              preStart = ''
                # Incomplete files keep their ACL when moved into the download directory.
                ${pkgs.acl}/bin/setfacl -m u:books:r-x,d:u:books:r-x \
                  ${torrents.download-dir} ${torrents.incomplete-dir} \
                  ${soulseek.downloads} ${soulseek.incomplete}

                # Prowlarr generates its key on first start. Never embed it in the store.
                umask 077
                key=$(${pkgs.libxml2.bin}/bin/xmllint --xpath 'string(/Config/ApiKey)' ${config.services.prowlarr.dataDir}/config.xml)
                slskd_key=$(cat ${config.sops.secrets.slskd_api_key.path})
                test -n "$key"
                test -n "$slskd_key"
                printf 'PROWLARR_API_KEY=%s\nSLSKD_API_KEY=%s\n' "$key" "$slskd_key" > /run/shelfmark/sources.env
              '';
            }
          ];
        };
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
            redir /shelfmark /shelfmark/ 308
            @notOwner {
              path /shelfmark/* /audiobookshelf/*
              not remote_ip ${lib.concatStringsSep " " ownerIPs}
            }
            respond @notOwner 403
            redir /audiobookshelf /audiobookshelf/ 308
            handle /audiobookshelf/* {
              reverse_proxy ${common.dial "127.0.0.1" audio}
            }
            handle /shelfmark/* {
              reverse_proxy ${common.dial "127.0.0.1" shelfmark}
            }
            handle {
              reverse_proxy ${common.dial "127.0.0.1" app}
            }
          }
        '';
      };
    };
}
