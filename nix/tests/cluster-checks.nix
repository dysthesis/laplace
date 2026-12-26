{
  pkgs,
  lib,
  inputs,
  self,
  cluster,
  nixosConfigurations,
}: {
  books = let
    inherit (cluster) manifest;
    cfg = nixosConfigurations.apollo.config;
    inherit (cfg.virtualisation.oci-containers.containers) books shelfmark;
    common = import ../../system/services/service-common.nix {inherit lib;};
    inherit (manifest.nodes) kobo;
    domain = manifest.endpoints.books.https.domain;
    site = cfg.services.caddy.virtualHosts.${domain}.extraConfig;
    ownerRule = lib.findFirst (line: lib.hasPrefix "not remote_ip " (lib.trim line)) "" (lib.splitString "
" site);
  in
    assert books.ports == ["127.0.0.1:8083:8083"];
    assert builtins.elem "/srv/books" cfg.mnemosyne.dirs;
    assert builtins.elem "/srv/books/library:/calibre-library" books.volumes;
    assert builtins.elem "/srv/books/ingest:/cwa-book-ingest" books.volumes;
    assert lib.all (ip: builtins.elem ip (common.httpsSourceIPs manifest "books")) [kobo.ip kobo.ip6];
    assert lib.hasInfix (common.denyOtherHTTPSClients manifest "books") site;
    assert shelfmark.ports == [] && builtins.elem "--network=host" shelfmark.extraOptions;
    assert shelfmark.environment.FLASK_HOST == "127.0.0.1" && shelfmark.environment.FLASK_PORT == "8084";
    assert shelfmark.environment.PROWLARR_TORRENT_CLIENT == "transmission" && cfg.services.transmission.enable;
    assert builtins.elem "/srv/media/downloads/torrents:/srv/media/downloads/torrents:ro" shelfmark.volumes;
    assert builtins.elem "/srv/media/downloads/soulseek:/srv/media/downloads/soulseek:ro" shelfmark.volumes;
    assert cfg.services.flaresolverr.enable && shelfmark.environment.EXT_BYPASSER_URL == "http://127.0.0.1:8191";
    assert shelfmark.environment.PROWLARR_URL == "http://127.0.0.1:9696/prowlarr";
    assert shelfmark.environment.SLSKD_URL == "http://127.0.0.1:5030/slskd";
    assert !(shelfmark.environment ? PROWLARR_API_KEY || shelfmark.environment ? SLSKD_API_KEY);
    assert builtins.elem "/srv/books/library:/calibre-library:ro" shelfmark.volumes;
    assert builtins.elem "/srv/books/ingest:/books" shelfmark.volumes;
    assert shelfmark.environment.URL_BASE == "/shelfmark" && lib.hasInfix "handle /shelfmark/*" site;
    assert lib.hasInfix "respond @notOwner 403" site && lib.hasInfix "path /shelfmark/* /audiobookshelf/*" site;
    assert cfg.services.audiobookshelf.host == "127.0.0.1" && lib.hasInfix "reverse_proxy 127.0.0.1:13378" site;
    assert builtins.elem "/srv/books/audio:/audiobooks" shelfmark.volumes && shelfmark.environment.DESTINATION_AUDIOBOOK == "/audiobooks";
    assert lib.hasInfix manifest.nodes.phone.ip ownerRule && lib.all (ip: !(builtins.elem ip (lib.splitString " " ownerRule))) [kobo.ip kobo.ip6];
      pkgs.writeText "books-contract" "pass";
  suwayomi = let
    cfg = nixosConfigurations.apollo.config;
    inherit (cluster.manifest.endpoints.suwayomi) app https;
    inherit (cluster.manifest) network;
    inherit (cfg.services) suwayomi-server;
    koboToApollo =
      lib.filter (c:
        builtins.elem "kobo" c.sourceNodes && builtins.elem "apollo" c.destinationNodes)
      network.connections;
    music = cluster.manifest.endpoints.music.https;
    common = import ../../system/services/service-common.nix {inherit lib;};
    sourceIPs = common.httpsSourceIPs cluster.manifest;
    inherit (cfg.services.caddy) virtualHosts;
    kobo = cluster.manifest.nodes.kobo;
  in
    assert suwayomi-server.enable && !suwayomi-server.openFirewall;
    assert suwayomi-server.settings.server.ip == "127.0.0.1" && suwayomi-server.settings.server.port == app.port;
    assert cfg.systemd.services.suwayomi-server.unitConfig.RequiresMountsFor
    == [
      suwayomi-server.dataDir
      suwayomi-server.settings.server.downloadsPath
    ];
    assert suwayomi-server.settings.server.downloadAsCbz;
    assert builtins.elem suwayomi-server.dataDir cfg.mnemosyne.dirs;
    assert builtins.elem suwayomi-server.settings.server.downloadsPath cfg.mnemosyne.dirs;
    assert cfg.networking.firewall.enable && !(builtins.elem https.port cfg.networking.firewall.allowedTCPPorts);
    assert https.port == 443 && music.port == https.port && music.host == https.host;
    assert lib.all (ip: builtins.elem ip (sourceIPs "suwayomi") && !(builtins.elem ip (sourceIPs "music"))) [kobo.ip kobo.ip6];
    assert lib.hasInfix (common.denyOtherHTTPSClients cluster.manifest "suwayomi") virtualHosts.${https.domain}.extraConfig;
    assert lib.hasInfix (common.denyOtherHTTPSClients cluster.manifest "music") virtualHosts.${music.domain}.extraConfig;
    assert map (c: {inherit (c) owner ports sources;}) koboToApollo
    == map (owner: {
      inherit owner;
      ports = ["tcp/443"];
      sources = ["tag:reader"];
    }) ["books" "suwayomi"];
    assert lib.any (r: r.name == https.domain && r.value == cluster.manifest.nodes.apollo.ip) network.dnsRecords;
      pkgs.writeText "suwayomi-contract" "pass";
  transmission = let
    inherit (cluster) manifest;
    inherit (manifest) network nodes;
    inherit (manifest.endpoints.transmission) https rpc peer peer-udp;
    apollo = nixosConfigurations.apollo;
    cfg = apollo.config;
    inherit (cfg.services) transmission;
    inherit (cfg.networking) firewall;
    common = import ../../system/services/service-common.nix {inherit lib;};
    ownerDevices = lib.filterAttrs (_: node: builtins.elem "owner-device" node.tags) nodes;
    grants = lib.filter (connection: connection.owner == "transmission") network.connections;
    vhost = cfg.services.caddy.virtualHosts.${https.domain};
    routeParts = lib.splitString "route {" vhost.extraConfig;
    routeLines = map lib.trim (lib.splitString "\n" (lib.last routeParts));
    downloadsRoot = "/srv/media/downloads";
    downloadsDir = "${downloadsRoot}/torrents";
    stateDir = "/var/lib/transmission";
    downloadsPermissions = {
      mode = "2770";
      user = "root";
      group = "media-downloads";
    };
    mounts = ["/srv/media" stateDir];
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
      rpc-authentication-required = false;
    };
  in
    assert rpc.host == "apollo" && rpc.scope == "loopback" && rpc.protocol == "tcp" && rpc.listenAddress == "127.0.0.1" && rpc.port == 9091;
    assert peer.host == rpc.host && peer.scope == "lan" && peer.protocol == "tcp" && peer.listenAddress == "0.0.0.0" && peer.port == 51413;
    assert peer-udp == peer // {protocol = "udp";};
    assert https.host == rpc.host && https.scope == "tailnet" && https.protocol == "tcp" && https.port == 443 && https.shared == "caddy";
    assert https.domain == "torrents.dysthesis.com" && https.publishDNS;
    assert builtins.elem {
      name = https.domain;
      type = "A";
      value = nodes.apollo.ip;
    }
    network.dnsRecords;
    assert map (connection: {inherit (connection) sources sourceNodes destinationNodes ports;}) grants
    == [
      {
        sources = ["tag:owner-device"];
        sourceNodes = builtins.attrNames ownerDevices;
        destinationNodes = ["apollo"];
        ports = ["tcp/443"];
      }
    ];
    assert vhost.logFormat == null;
    assert builtins.length routeParts == 2;
    assert lib.filter (line: line != "") routeLines
    == lib.splitString "\n" (lib.trim (common.denyOtherHTTPSClients manifest "transmission"))
    ++ ["handle /transmission/rpc {" "reverse_proxy 127.0.0.1:9091" "}" "respond 404" "}"];
    assert transmission.enable && transmission.openPeerPorts && !transmission.openRPCPort;
    assert transmission.package == apollo.pkgs.transmission_4;
    assert transmission.group == downloadsPermissions.group && cfg.users.users.transmission.group == transmission.group;
    assert transmission.downloadDirPermissions == downloadsPermissions.mode;
    assert builtins.intersectAttrs downloadsPermissions cfg.systemd.tmpfiles.settings."10-apollo-media".${downloadsRoot}.d == downloadsPermissions;
    assert builtins.elem transmission.group cfg.users.users.lidarr.extraGroups;
    assert builtins.intersectAttrs settings transmission.settings == settings;
    assert builtins.elem stateDir cfg.mnemosyne.dirs;
    assert cfg.systemd.services.transmission.unitConfig.RequiresMountsFor == mounts;
    assert cfg.systemd.services.transmission-setup.unitConfig.RequiresMountsFor == mounts;
    assert builtins.elem "transmission-setup.service" cfg.systemd.services.transmission.requires;
    assert firewall.enable && !(builtins.elem https.port firewall.allowedTCPPorts) && !(builtins.elem rpc.port firewall.allowedTCPPorts);
    assert builtins.elem peer.port firewall.allowedTCPPorts && builtins.elem peer-udp.port firewall.allowedUDPPorts;
      pkgs.writeText "transmission-contract" "pass";

  cluster-contracts = let
    contracts = import ./cluster.nix {inherit lib;};
  in
    builtins.deepSeq cluster.manifest (builtins.deepSeq contracts
      (pkgs.writeText "cluster-contracts.json" (builtins.toJSON contracts)));

  cluster-global-validation = let
    contracts = import ./cluster-evaluators.nix {inherit lib inputs self;};
  in
    builtins.deepSeq contracts (pkgs.writeText "cluster-evaluators.json" (builtins.toJSON contracts));

  cluster-personal-services = let
    checks =
      (import ./personal-services.nix {
        inherit pkgs;
        sopsModule = inputs.sops-nix.nixosModules.sops;
      }).checks;
  in
    builtins.deepSeq checks (pkgs.writeText "personal-service-contracts.json" (builtins.toJSON checks));

  cluster-lifecycle = import ./cluster-lifecycle.nix {
    inherit pkgs;
    sopsModule = inputs.sops-nix.nixosModules.sops;
  };

  cluster-adguard-caddy = import ./adguard-caddy.nix {
    inherit pkgs;
    sopsModule = inputs.sops-nix.nixosModules.sops;
  };

  endpoint-dials = let
    contracts = import ./endpoint-dials.nix {inherit lib;};
  in
    builtins.deepSeq contracts (pkgs.writeText "endpoint-dials.json" (builtins.toJSON contracts));

  cluster-evaluator-parity = let
    selected = config: {
      applications = lib.mapAttrs (_: value: value.enable or null) config.laplace.services;
      inherit (config.services.caddy) virtualHosts;
      containers = builtins.attrNames config.virtualisation.oci-containers.containers;
      nodes = config.laplace.tailnet.nodes;
    };
    checks =
      lib.mapAttrs (
        name: node:
          assert lib.all (a: a.assertion) node.config.assertions;
          assert lib.all (a: a.assertion) nixosConfigurations.${name}.config.assertions;
            selected node.config == selected nixosConfigurations.${name}.config
      )
      self.colmenaHive.nodes;
  in
    assert lib.all (value: value) (builtins.attrValues checks);
      pkgs.writeText "cluster-evaluator-parity.json" (builtins.toJSON checks);
}
