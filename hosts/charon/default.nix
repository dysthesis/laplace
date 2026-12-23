{
  config,
  pkgs,
  ...
}: {
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 1;
      memory = 1024; # MiB
      balloon = 256; # MiB. tailscaled uses approximately 30–50 MiB at idle.
      diskSize = "20G";
    };

    security = {
      privesc = "doas";
      apparmor.enable = true;
    };

    zram.enable = true;
    services = {
      telemetry = {
        role = "exit";
        clientIdentity = {
          certificateFile = config.sops.secrets.telemetry_client_certificate.path;
          keyFile = config.sops.secrets.telemetry_client_key.path;
        };
      };
      tailscale = {
        enable = true;
        # This option enables IPv4 and IPv6 forwarding.
        advertiseExitNode = true;
      };
      beszel.agent = {
        environmentFile = config.sops.secrets.beszel_agent_env.path;
      };
    };
  };

  sops.secrets = {
    beszel_agent_env.sopsFile = ../../system/secrets/charon.yaml;
    telemetry_client_certificate = {
      sopsFile = ../../system/secrets/charon.yaml;
      restartUnits = ["vmagent.service" "systemd-journal-upload.service"];
    };
    telemetry_client_key = {
      sopsFile = ../../system/secrets/charon.yaml;
      restartUnits = ["vmagent.service" "systemd-journal-upload.service"];
    };
  };
  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
