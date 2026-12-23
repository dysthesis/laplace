{pkgs, ...}: {
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 2;
      memory = 5120; # MiB, for Karakeep's Node.js processes and Chromium
      balloon = 1280; # MiB, minimum for PostgreSQL and application processes
      diskSize = "32G";
    };

    security = {
      privesc = "doas";
      apparmor.enable = true;
    };

    zram.enable = true;

    services = {
      tailscale.enable = true;
      telemetry.role = "apps";

      caddy = {
        enable = true;
        email = "dysthesis@protonmail.com";
        openFirewall = false; # Open port 443 only on tailscale0.
        cloudflare = {
          enable = true;
          sopsFile = ../../system/secrets/mimir.yaml;
        };
      };
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
