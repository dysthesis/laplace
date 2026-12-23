{pkgs, ...}: {
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 2;
      memory = 5120; # MiB, for Karakeep's Node.js processes and Chromium
      balloon = 1280; # MiB, minimum for PostgreSQL and application processes
      diskSize = "32G";
    };

    services = {
      tailscale.enable = true;
      telemetry.role = "apps";
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
