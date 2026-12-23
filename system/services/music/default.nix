{
  config,
  cluster,
  lib,
  pkgs,
  ...
}: let
  cfg = config.laplace.services.music;
  musicHost = cfg.domain;
  common = import ../service-common.nix {inherit lib;};
  downloadsDir = "/srv/media/downloads";
  slskdDownloadsDir = "${downloadsDir}/soulseek";
  aurralDir = "/var/lib/aurral";
  musicDir = "/srv/media/music";
  # This nightly also has a permanent GitHub release with the same SHA-256.
  lidarrNightly = pkgs.stdenv.mkDerivation rec {
    pname = "lidarr-nightly";
    version = "4.0.0.5292";
    src = pkgs.fetchurl {
      url = "https://github.com/Lidarr/Lidarr/releases/download/v${version}/Lidarr.develop.${version}.linux-core-x64.tar.gz";
      sha256 = "6b014ced8c35877473862bec9001fd755b4d24c107153a1e9e9e51d9c4076046";
    };
    nativeBuildInputs = [pkgs.autoPatchelfHook pkgs.makeWrapper];
    buildInputs = [pkgs.stdenv.cc.cc.lib];
    dontBuild = true;
    dontStrip = true;
    installPhase = ''
      mkdir -p "$out/lib/lidarr" "$out/bin"
      cp -a . "$out/lib/lidarr/"
      # Nix owns updates. LTTng tracing is optional in the bundled .NET runtime.
      rm -rf "$out/lib/lidarr/Lidarr.Update" "$out/lib/lidarr/libcoreclrtraceptprovider.so"
      makeWrapper "$out/lib/lidarr/Lidarr" "$out/bin/Lidarr" \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath (with pkgs; [icu openssl zlib krb5 sqlite])}
    '';
    meta.platforms = ["x86_64-linux"];
  };
  tubifarryZip = pkgs.fetchurl {
    url = "https://github.com/TypNull/Tubifarry/releases/download/v2.4.0/Tubifarry-v2.4.0.net10.0.zip";
    sha256 = "f8c1e01c46c3e77bd06b70a7a041226fc7083de1c9e90a44cc68ee9737d83f54";
  };
  tubifarry = pkgs.runCommand "tubifarry-2.4.0" {} ''
    ${pkgs.unzip}/bin/unzip -q ${tubifarryZip} -d "$out"
    test -f "$out/Lidarr.Plugin.Tubifarry.dll"
  '';
  proxyDefaults = ''
    tls {
      dns cloudflare {env.CF_API_TOKEN}
      # The tailnet DNS stub returns NOTIMP for the music host SOA query.
      resolvers 10.0.20.1
      # Apollo cannot query authoritative DNS directly. Let ACME validate the TXT record.
      propagation_delay 60s
      propagation_timeout -1
    }

    header {
      -Server
      Strict-Transport-Security "max-age=31536000"
      X-Content-Type-Options "nosniff"
    }

    @notSSE not header Accept *text/event-stream*
    encode @notSSE

  '';
  servarrHardening = {
    CapabilityBoundingSet = "";
    LockPersonality = true;
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectClock = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectHostname = true;
    ProtectKernelLogs = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;
    ProtectSystem = "full";
    RemoveIPC = true;
    RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK"];
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
  };
in {
  options.laplace.services.music =
    {
      enable = lib.mkEnableOption "the shared music automation pipeline";
    }
    // import ./settings.nix {inherit lib;};

  config = lib.mkIf cfg.enable {
    sops = {
      secrets = {
        soulseek_username.sopsFile = cfg.sopsFile;
        soulseek_password.sopsFile = cfg.sopsFile;
        slskd_api_key.sopsFile = cfg.sopsFile;
        slskd_web_password.sopsFile = cfg.sopsFile;
      };
      templates = {
        "slskd.env" = {
          owner = "slskd";
          group = "media-downloads";
          restartUnits = ["slskd.service"];
          content = ''
            SLSKD_SLSK_USERNAME=${config.sops.placeholder.soulseek_username}
            SLSKD_SLSK_PASSWORD=${config.sops.placeholder.soulseek_password}
            SLSKD_USERNAME=apollo
            SLSKD_PASSWORD=${config.sops.placeholder.slskd_web_password}
            SLSKD_API_KEY=role=Administrator;cidr=127.0.0.1/32,::1/128;${config.sops.placeholder.slskd_api_key}
          '';
        };
      };
    };
    laplace.docker.enable = true;
    virtualisation.oci-containers.containers.aurral = {
      image = "ghcr.io/lklynet/aurral:3.3.0@sha256:8804166fbf0131594d357c0474794d2428100dc9e5055d026bbc7c90e2343c32";
      # Rootful Podman: use host loopback for both Caddy and the Lidarr plugin.
      networks = ["host"];
      environment = {
        AURRAL_HOST = "127.0.0.1";
        PORT = "3001";
      };
      extraOptions = ["--cap-drop=NET_RAW" "--security-opt=no-new-privileges"];
      environmentFiles = ["/run/aurral/identity.env"];
      volumes = [
        "${aurralDir}:/config"
        "/srv/media/aurral:/data"
        "${musicDir}:/library:ro"
        "${slskdDownloadsDir}:/soulseek:ro"
      ];
    };
    users.groups.aurral = {};
    users.users.aurral = {
      isSystemUser = true;
      group = "aurral";
    };
    services = {
      flaresolverr = {
        enable = true;
        openFirewall = false;
      };

      prowlarr = {
        enable = true;
        openFirewall = false;
        settings = {
          log.analyticsEnabled = false;
          server = {
            bindaddress = "127.0.0.1";
            port = 9696;
            urlbase = "/prowlarr";
          };
        };
      };

      lidarr = {
        package = lidarrNightly;
        enable = true;
        group = "navidrome"; # Navidrome has read-only access to imported music.
        openFirewall = false;
        settings = {
          log.analyticsEnabled = false;
          auth = {
            method = "Forms";
            required = "Enabled";
            trustCgnatIpAddresses = false;
          };
          server = {
            bindaddress = "127.0.0.1";
            port = 8686;
            urlbase = "/lidarr";
          };
        };
      };

      slskd = {
        enable = true;
        group = "media-downloads";
        environmentFile = config.sops.templates."slskd.env".path;
        openFirewall = false;
        settings = {
          auth = {
            method = "Forms";
            required = "Disabled";
            trustCgnatIpAddresses = false;
          };

          directories = {
            downloads = slskdDownloadsDir;
            incomplete = "${slskdDownloadsDir}/incomplete";
          };
          shares = {
            directories = [];
            filters = [];
          };
          soulseek = {
            listen_ip_address = "0.0.0.0";
            listen_port = 50300;
          };
          web = {
            ip_address = "127.0.0.1";
            port = 5030;
            url_base = "/slskd";
            https.disabled = true;
            authentication.disabled = false;
          };
        };
      };

      navidrome = {
        enable = true;
        openFirewall = false;
        settings = {
          Address = "127.0.0.1";
          BaseUrl = "https://${musicHost}";
          EnableInsightsCollector = false;
          MusicFolder = musicDir;
          Port = 4533;
        };
      };
    };

    users = {
      groups.media-downloads = {};
      users.lidarr.extraGroups = ["media-downloads"];
    };

    systemd = {
      services = {
        flaresolverr.environment = {
          HOST = "127.0.0.1";
          LOG_LEVEL = "warning";
        };
        lidarr.serviceConfig =
          servarrHardening
          // {
            BindReadOnlyPaths = ["${tubifarry}:${config.services.lidarr.dataDir}/plugins/TypNull/Tubifarry"];
            ReadWritePaths = [config.services.lidarr.dataDir downloadsDir musicDir];
            SupplementaryGroups = ["media-downloads"];
            UMask = "0027";
          };
        slskd = {
          requires = ["slskd-prepare.service"];
          after = ["slskd-prepare.service"];
          serviceConfig = {
            Restart = lib.mkForce "always";
            RestartSec = "5s";
            UMask = "0007";
          };
        };
        slskd-prepare = {
          description = "Prepare slskd download directories";
          before = ["slskd.service"];
          unitConfig.RequiresMountsFor = downloadsDir;
          serviceConfig.Type = "oneshot";
          script = ''
              ${pkgs.coreutils}/bin/test -d ${lib.escapeShellArg downloadsDir}
              ${pkgs.coreutils}/bin/install -d -m 2770 -o slskd -g media-downloads \
                ${lib.escapeShellArg slskdDownloadsDir} \
              ${lib.escapeShellArg "${slskdDownloadsDir}/incomplete"}
            # Files retain the ACL when slskd moves them out of incomplete.
            # Aurral copies them from its read-only mount into its own library.
            ${pkgs.acl}/bin/setfacl -m u:aurral:r-x,d:u:aurral:r-x \
              ${lib.escapeShellArg slskdDownloadsDir} \
              ${lib.escapeShellArg "${slskdDownloadsDir}/incomplete"}
          '';
        };
        podman-aurral = {
          requires = ["slskd-prepare.service"];
          after = ["slskd-prepare.service"];
          unitConfig.RequiresMountsFor = [aurralDir musicDir slskdDownloadsDir];
          serviceConfig.RuntimeDirectory = "aurral";
          preStart = lib.mkBefore ''
            install -d -m 0700 -o aurral -g aurral ${aurralDir} /srv/media/aurral
            printf 'PUID=%s\nPGID=%s\n' "$(id -u aurral)" "$(stat -c %g ${musicDir})" > /run/aurral/identity.env
          '';
          path = [pkgs.coreutils];
        };
        # Aurral writes single-track and fallback downloads into its own library.
        # Navidrome reads it as a second library; add it once in Navidrome's
        # Settings → Libraries at this path.
        navidrome.serviceConfig.BindReadOnlyPaths = ["/srv/media/aurral/music"];
        prowlarr.serviceConfig =
          servarrHardening
          // {
            UMask = "0077";
          };
      };
      tmpfiles.settings = {
        "10-apollo-media" = {
          "/srv/media".d = {
            mode = "0751";
            user = "root";
            group = "root";
          };
          ${downloadsDir}.d = {
            mode = "2770";
            user = "root";
            group = "media-downloads";
          };
        };
        # Override create-only defaults so Lidarr can write and Navidrome can only read.
        navidromeDirs.${musicDir}.d = {
          mode = lib.mkForce "2750";
          user = lib.mkForce "lidarr";
          group = lib.mkForce "navidrome";
        };
      };
    };

    mnemosyne.dirs = [
      "/var/lib/private/prowlarr"
      "/var/lib/lidarr"
      "/var/lib/slskd"
      "/var/lib/soularr" # Retain old state for rollback; its timer is no longer active.
      aurralDir
      "/var/lib/navidrome"
      "/srv/media"
    ];
    laplace.services.caddy.enable = true;
    services.caddy.virtualHosts."${musicHost}:8443" = {
      logFormat = null;
      extraConfig = ''
        ${proxyDefaults}
        reverse_proxy 127.0.0.1:3001
      '';
    };
    services.caddy.virtualHosts.${musicHost} = {
      # Service URLs can contain API keys. Do not log request URIs.
      logFormat = null;
      extraConfig = ''
        ${proxyDefaults}
        route {
          ${common.denyOtherHTTPSClients cluster "music"}
          @requests path /request /request/
          redir @requests https://${musicHost}:8443/ 302
          @plugin path /tubifarry /tubifarry/
          redir @plugin /lidarr/system/plugins 302
          redir /prowlarr /prowlarr/ 308
          redir /lidarr /lidarr/ 308
          redir /slskd /slskd/ 308

          handle /prowlarr/* {
            reverse_proxy 127.0.0.1:9696
          }
          handle /lidarr/* {
            reverse_proxy 127.0.0.1:8686
          }
          handle /slskd/* {
            reverse_proxy 127.0.0.1:5030
          }
          handle {
            reverse_proxy 127.0.0.1:4533
          }
        }
      '';
    };
  };
}
