# Keep untrusted CI jobs on VLAN80, separate from Forgejo on VLAN70.
{pkgs, ...}: {
  boot.binfmt.emulatedSystems = ["aarch64-linux"];
  programs.ccache.enable = true;

  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 4;
      memory = 6144; # MiB, for Nix evaluation and builds
      balloon = 6144; # MiB. Fixed memory is necessary for Nix CI.
      # This capacity is an estimate. Measure disk use before you increase it or enable garbage collection.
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

    services.telemetry.role = "ci-runner";
  };

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
