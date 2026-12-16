{lib}: let
  common = import ../service-common.nix {inherit lib;};
  stateDir = "/var/lib/transmission";
  downloadsDir = "/srv/media/downloads/torrents";
  endpoints = {instance, ...}: let
    peer = {
      inherit (instance) host;
      protocol = "tcp";
      port = 51413;
      listenAddress = "0.0.0.0";
      scope = "lan";
    };
  in {
    inherit peer;
    peer-udp = peer // {protocol = "udp";};
    rpc = {
      inherit (instance) host;
      protocol = "tcp";
      port = 9091;
      listenAddress = "127.0.0.1";
      scope = "loopback";
    };
    inherit (common.webEndpoints instance) https;
  };
in {
  inherit endpoints;
  settings = {inherit (common) domain;};
  endpointNames = ["rpc" "https" "peer" "peer-udp"];
  resources = _: [
    {
      kind = "path";
      value = stateDir;
    }
    {
      kind = "path";
      value = downloadsDir;
      shared = "apollo-media";
    }
  ];
  validate = {
    instance,
    cluster,
  }: let
    host = cluster.hosts.${instance.host};
  in [
    {
      assertion = host.trust == "trusted" && host.tailnet != null && builtins.elem "persistent" host.storage && builtins.elem "media" host.storage;
      message = "transmission requires trusted Tailnet server with persistent media storage";
    }
  ];
  activation = [["services" "transmission" "enable"]];
  project = {
    instance,
    hostName,
    cluster,
  }: {
    config,
    pkgs,
    ...
  }: let
    inherit (cluster.endpoints.transmission) https peer rpc;
    mounts = ["/srv/media" stateDir];
  in
    lib.optionalAttrs (hostName == instance.host) {
      assertions = [
        {
          assertion = config.networking.firewall.enable && !config.laplace.services.caddy.openFirewall && config.laplace.services.caddy.cloudflare.enable;
          message = "transmission requires a tailnet-only Caddy with DNS-01 TLS";
        }
      ];
      users.groups.media-downloads = {};
      services.transmission = {
        enable = true;
        package = pkgs.transmission_4;
        group = "media-downloads";
        openPeerPorts = true;
        openRPCPort = false;
        downloadDirPermissions = "2770";
        settings = {
          download-dir = downloadsDir;
          incomplete-dir-enabled = true;
          incomplete-dir = "${downloadsDir}/.incomplete";
          umask = "007";
          peer-port = peer.port;
          peer-port-random-on-start = false;
          port-forwarding-enabled = false;
          rpc-bind-address = rpc.listenAddress;
          rpc-port = rpc.port;
          rpc-url = "/transmission/";
          rpc-host-whitelist-enabled = true;
          rpc-host-whitelist = https.domain;
          rpc-whitelist-enabled = true;
          rpc-whitelist = "127.0.0.1,::1";
          # Tailnet grants and Caddy's peer-address check control access, as for Suwayomi.
          # Add rpc-password via credentialsFile if local processes on Apollo become untrusted.
          rpc-authentication-required = false;
        };
      };
      # Transmission 4.1 takes an fcntl lock on its config dir; the upstream AppArmor profile grants
      # only rw there, so the lock fails with EACCES and the daemon reports another instance.
      security.apparmor.includes."local/bin.transmission-daemon" = ''
        owner ${stateDir}/.config/transmission-daemon/lock k,
      '';
      systemd.services = {
        transmission = {
          # The upstream setup unit orders directory creation before the daemon but is not pulled in by it.
          requires = ["transmission-setup.service"];
          unitConfig.RequiresMountsFor = mounts;
        };
        transmission-setup.unitConfig.RequiresMountsFor = mounts;
      };
      mnemosyne.dirs = [stateDir];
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
              ${common.denyOtherHTTPSClients cluster "transmission"}
              handle /transmission/rpc {
                  reverse_proxy ${common.dial "127.0.0.1" rpc}
              }
              respond 404
          }
        '';
      };
    };
}
