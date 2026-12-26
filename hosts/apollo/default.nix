{
  pkgs,
  lib,
  ...
}: {
  # A changed local include did not invalidate the cached Transmission policy.
  security.apparmor.enableCache = lib.mkForce false;
  laplace = {
    profiles = ["proxmox"];
    proxmox = {
      cores = 4;
      memory = 6144;
      balloon = 4096; # MiB. Concurrent media service starts exhaust 2 GiB.
      diskSize = "256G";
    };

    security = {
      polkit.enable = true;
      firewallPolicy.enable = true;
      fail2ban.enable = true;
    };
  };

  # Restore UID and GID maps before activation assigns service accounts.
  mnemosyne.dirs = ["/var/lib/nixos"];
  fileSystems."/var/lib/nixos".neededForBoot = true;

  environment.systemPackages = with pkgs; [
    vim
    git
  ];
}
