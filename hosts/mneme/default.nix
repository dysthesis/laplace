{pkgs, ...}: {
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 4;
      memory = 8096; # MiB, maximum
      balloon = 2048; # MiB, minimum
      diskSize = "256G";
    };

    services = {
      tailscale.enable = true;
      telemetry.role = "photos";
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
