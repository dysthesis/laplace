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
      polkit.enable = true;
      firewallPolicy.enable = true;
      fail2ban.enable = true;
    };
    services = {
      tailscale.enable = true;
      telemetry.role = "notifications";
    };
  };

  environment.systemPackages = with pkgs; [git vim];
}
