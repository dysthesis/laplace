{pkgs, ...}: {
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 1;
      memory = 2048;
      balloon = 1280;
      diskSize = "16G";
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
      tailscale.enable = true;
      telemetry.role = "notifications";
      caddy = {
        enable = true;
        email = "dysthesis@protonmail.com";
        openFirewall = false;
        cloudflare = {
          enable = true;
          sopsFile = ../../system/secrets/horos.yaml;
        };
      };
    };
  };

  environment.systemPackages = with pkgs; [git vim];
}
