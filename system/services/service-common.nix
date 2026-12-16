{lib}: rec {
  domain = lib.mkOption {
    type = lib.types.str;
    description = "Application hostname; recipes explicitly declare whether it owns a route and DNS record.";
  };
  sopsFile = lib.mkOption {
    type = lib.types.path;
    description = "Encrypted source of this application's existing credentials, independent of placement.";
  };

  # Host:port syntax brackets IPv6, but never changes the listening address.
  bindAddress = address: lib.removeSuffix "]" (lib.removePrefix "[" address);
  hostAddress = address:
    if lib.hasInfix ":" address
    then "[${bindAddress address}]"
    else address;
  hostPort = address: port: "${hostAddress address}:${toString port}";
  # Use loopback for wildcard listeners. Keep explicit non-loopback addresses unchanged.
  dial = defaultDial: endpoint:
    hostPort (
      if builtins.elem endpoint.listenAddress ["0.0.0.0" "127.0.0.1" "localhost"]
      then defaultDial
      else if builtins.elem endpoint.listenAddress ["::" "[::]"]
      then "::1"
      else endpoint.listenAddress
    )
    endpoint.port;

  appEndpoint = instance: {
    host = instance.host;
    protocol = "tcp";
    port = instance.settings.port;
    listenAddress = instance.settings.listenAddress;
    scope =
      if builtins.elem instance.settings.listenAddress ["127.0.0.1" "localhost" "::1" "[::1]"]
      then "loopback"
      else "tailnet";
  };
  webEndpoints = instance: {
    https = {
      host = instance.host;
      protocol = "tcp";
      port = 443;
      listenAddress = "0.0.0.0";
      scope = "tailnet";
      domain = instance.settings.domain;
      publishDNS = true;
      shared = "caddy";
    };
    http = {
      host = instance.host;
      protocol = "tcp";
      port = 80;
      listenAddress = "0.0.0.0";
      scope = "tailnet";
      domain = instance.settings.domain;
      shared = "caddy";
    };
  };
  # A shared HTTPS port cannot enforce hostname-specific tailnet grants.
  httpsSourceIPs = cluster: service: let
    endpoint = cluster.endpoints.${service}.https;
    connections = lib.filter (c:
      c.owner
      == service
      && c.destinationNodes == [endpoint.host]
      && c.ports == ["tcp/${toString endpoint.port}"])
    cluster.network.connections;
    sources = lib.unique (lib.concatMap (c: c.sourceNodes) connections);
  in
    lib.concatMap (name: with cluster.nodes.${name}; [ip ip6]) sources;
  # Caddy must use the socket peer address, not client-supplied headers.
  denyOtherHTTPSClients = cluster: service: let
    ips = httpsSourceIPs cluster service;
  in
    if ips == []
    then "respond 403"
    else ''
      @denied not remote_ip ${lib.concatStringsSep " " ips}
      respond @denied 403
    '';
  postgresEndpoint = instance: {
    host = instance.host;
    protocol = "tcp";
    port = 5432;
    listenAddress = "localhost";
    scope = "loopback";
    shared = "postgresql";
  };
  postgresResources = database: [
    {
      kind = "path";
      value = "/var/lib/postgresql";
      shared = "postgresql";
    }
    {
      kind = "database-version";
      value = "16";
    }
    {
      kind = "database";
      value = database;
    }
    {
      kind = "database-user";
      value = database;
    }
  ];
  validate = name: {
    instance,
    cluster,
  }: let
    host = cluster.hosts.${instance.host} or null;
  in [
    {
      assertion = host != null && host.role == "server" && host.trust == "trusted" && host.tailnet != null && builtins.elem "persistent" host.storage;
      message = "${name} requires a trusted Tailnet server with persistent storage.";
    }
  ];
}
