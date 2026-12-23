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
      privesc = "doas";
      apparmor.enable = true;
      polkit.enable = true;
      firewallPolicy.enable = true;
      fail2ban.enable = true;
    };

    zram.enable = true;

    services = {
      telemetry.role = "dns";
      tailscale = {
        enable = true;
        # AdGuard uses port 53, so resolved must not start.
        denyDNS = true;
      };

      caddy = {
        enable = true;
        email = "dysthesis@protonmail.com";
        openFirewall = false; # Open port 443 only on tailscale0.
        cloudflare = {
          enable = true;
          sopsFile = ../../system/secrets/hermes.yaml;
        };
      };
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
