{
  lib,
  pkgs,
  ...
}: {
  networking = {
    firewall = {
      # Service rules control network ingress.
      # c-ares must connect to resolved at 127.0.0.53 through loopback.
      trustedInterfaces = lib.mkForce ["lo"];
    };
  };

  laplace = {
    harden = lib.mkForce ["malloc"];
    profiles = ["proxmox"];
    proxmox = {
      cores = 1;
      memory = 2048; # MiB
      balloon = 384; # MiB, minimum
      diskSize = "64G";
    };

    security = {
      privesc = "doas";
      apparmor.enable = true;
    };

    zram.enable = true;

    services.telemetry.role = "control-plane";
  };

  environment.systemPackages = with pkgs; [
    vim
    git
    age
  ];
}
