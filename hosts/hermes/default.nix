{
  pkgs,
  lib,
  ...
}: {
  laplace = {
    harden = lib.mkForce ["malloc"];
    profiles = ["proxmox"];
    proxmox = {
      cores = 1;
      memory = 2048; # MiB
      balloon = 384; # MiB, for AdGuard filters and logs
      diskSize = "64G";
    };

    security = {
      polkit.enable = true;
      firewallPolicy.enable = true;
      fail2ban.enable = true;
    };

    services = {
      telemetry.role = "dns";
      tailscale = {
        enable = true;
        # AdGuard uses port 53, so resolved must not start.
        denyDNS = true;
      };
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
