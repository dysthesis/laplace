{
  cluster,
  hostName,
}: {
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf mkMerge;
  common = import ../system/services/service-common.nix {inherit lib;};
  active = name: cluster.activeServices ? ${name};
  hasHub = active "beszel-hub";
  hasReceiver = active "observability";
  hub = cluster.services.beszel-hub;
  receiver = cluster.services.observability;
  host = cluster.hosts.${hostName};
  telemetry = config.laplace.services.telemetry;
  agent = config.laplace.services.beszel.agent;
  localReceiver = hasReceiver && receiver.host == hostName;
  hubAddress =
    if hasHub
    then cluster.hosts.${hub.host}
    else null;
  metrics = cluster.endpoints.observability.metrics-ingress;
  journal = cluster.endpoints.observability.journal-ingress;
  origin = e: "https://${e.domain}:${toString e.port}";
  secrets = ../system/secrets + "/${hostName}.yaml";
  # Admitted writers own a client key; the receiver keeps it if it relocates.
  hasIdentity = hasReceiver && receiver.settings.writers ? ${hostName};
  identitySecret = {
    sopsFile = secrets;
    restartUnits = ["vmagent.service" "systemd-journal-upload.service"];
  };
in {
  config = mkMerge [
    (mkIf hasIdentity {
      sops.secrets = {
        telemetry_client_certificate = identitySecret;
        telemetry_client_key = identitySecret;
      };
      laplace.services.telemetry.clientIdentity = lib.mapAttrs (_: lib.mkDefault) {
        certificateFile = config.sops.secrets.telemetry_client_certificate.path;
        keyFile = config.sops.secrets.telemetry_client_key.path;
      };
    })
    {
      laplace.services.caddy.enable = mkIf host.caddy true;
      laplace.services.tailscale.enable = mkIf (host.tailnet != null) true;
    }
    # Tailnet members expose :443 only via the trusted tailscale0 and need DNS-01,
    # since ACME cannot reach them. The public edge opens 80/443 itself.
    (mkIf (host.caddy && host.tailnet != null) {
      laplace.services.caddy = {
        email = "dysthesis@protonmail.com";
        openFirewall = false;
        cloudflare = {
          enable = true;
          sopsFile = secrets;
        };
      };
    })
    # WS mode: the env file supplies the hub-minted KEY and TOKEN.
    (mkIf (host.beszel == "push") {
      sops.secrets.beszel_agent_env.sopsFile = secrets;
      laplace.services.beszel.agent.environmentFile = config.sops.secrets.beszel_agent_env.path;
    })
    {
      laplace.services.telemetry.enable = host.telemetry;
      laplace.services.beszel.agent = {
        enable = host.beszel != null;
        mode =
          if host.beszel == null
          then "push"
          else host.beszel;
      };
      assertions = [
        {
          assertion = !telemetry.enable || hasReceiver;
          message =
            "cluster: telemetry on ${hostName} requires enabled observability";
        }
        {
          assertion = !agent.enable || hasHub;
          message =
            "cluster: Beszel agent on ${hostName} requires enabled beszel-hub";
        }
        {
          assertion =
            config.laplace.services.tailscale.enable
            == (host.tailnet != null);

          message =
            "cluster: ${hostName} Tailnet membership must match explicit managed identity";
        }
        {
          assertion =
            telemetry.enable
            == host.telemetry
            && agent.enable
            == (host.beszel != null);

          message =
            "cluster: ${hostName} machine consumers must be declared in the host inventory";
        }
        {
          assertion =
            !telemetry.enable
            || localReceiver
            || (telemetry.metrics.certificateFile
              != null
              && telemetry.journal.certificateFile != null);

          message =
            "cluster: remote telemetry writer ${hostName} needs its own client identity before observability relocation";
        }
      ];
    }
    (lib.optionalAttrs hasReceiver {
      networking.hosts = lib.mkIf (telemetry.enable && !localReceiver) {
        ${cluster.hosts.${receiver.host}.lan.ip} = [metrics.domain];
      };

      laplace.services.telemetry = mkIf telemetry.enable {
        metrics = {
          origin = lib.mkDefault (origin metrics);

          remoteWriteUrl =
            mkIf localReceiver
            "http://${common.dial
              cluster.endpoints.observability.metrics.listenAddress
              cluster.endpoints.observability.metrics}/api/v1/write";

          certificateFile =
            mkIf (!localReceiver)
            telemetry.clientIdentity.certificateFile;
          keyFile = mkIf (!localReceiver) telemetry.clientIdentity.keyFile;
        };
        journal = {
          origin = lib.mkDefault (origin journal);

          url = mkIf localReceiver "http://${common.dial
            cluster.endpoints.observability.logs.listenAddress
            cluster.endpoints.observability.logs}/insert/journald";

          certificateFile =
            mkIf (!localReceiver)
            telemetry.clientIdentity.certificateFile;

          keyFile = mkIf (!localReceiver) telemetry.clientIdentity.keyFile;
        };
      };
    })

    (lib.optionalAttrs hasHub (mkIf (agent.enable && agent.mode == "push") {
      laplace.services.beszel.agent.hubUrl =
        if hub.host == hostName
        then "http://${common.dial
          "localhost"
          cluster.endpoints.beszel-hub.app}"
        else "https://${cluster.endpoints.beszel-hub.https.domain}";

      networking.hosts =
        lib.optionalAttrs
        config.laplace.services.tailscale.denyDNS {
          ${hubAddress.tailnet.ip} = [
            cluster.endpoints.beszel-hub.https.domain
          ];
        };
    }))

    (lib.optionalAttrs hasHub (mkIf (agent.enable && agent.mode == "pull") {
      laplace.services.beszel.agent = {
        key = hub.settings.agentPublicKey;
        trustedHubs = [
          (
            if host.tailnet != null
            then hubAddress.tailnet.ip
            else hubAddress.lan.ip
          )
        ];
      };
    }))
  ];
}
