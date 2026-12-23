{pkgs, ...}: {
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
      telemetry.role = "exit";
      tailscale = {
        enable = true;
        # This option enables IPv4 and IPv6 forwarding.
        advertiseExitNode = true;
      };
    };
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
