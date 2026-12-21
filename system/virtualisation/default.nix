{
  pkgs,
  config,
  lib,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.laplace.virtualisation;
in {
  options.laplace.virtualisation.enable = mkEnableOption "Whether or not to enable virtualisation capabilities";
  config = mkIf cfg.enable {
    mnemosyne.dirs = ["/var/lib/libvirt"];

    virtualisation = {
      spiceUSBRedirection.enable = true;

      libvirtd = {
        enable = true;

        parallelShutdown = 10;
        qemu = {
          package = pkgs.qemu_kvm;
          runAsRoot = true;
          swtpm.enable = true;
        };

        onBoot = "ignore";
        onShutdown = "shutdown";
      };
    };
    services.spice-vdagentd.enable = true;

    programs.virt-manager.enable = true;

    environment.systemPackages = with pkgs; [
      virt-manager
      virt-viewer
      qemu_kvm
      # Share ~302 MiB of firmware with libvirt's QEMU, not its path-specific descriptors.
      (qemu.overrideAttrs (old: {
        postFixup =
          old.postFixup
          + ''
            for image in "$out"/share/qemu/edk2-*.fd; do
              shared="${qemu_kvm}/share/qemu/''${image##*/}"
              if [[ -f "$image" && ! -L "$image" && ! -x "$image" &&
                    -f "$shared" && ! -L "$shared" && ! -x "$shared" ]] &&
                 cmp -s "$image" "$shared"; then
                ln -sfn "$shared" "$image"
              fi
            done
          '';
      }))
    ];

    # Let virt-manager guests use the PulseAudio socket.
    services.pulseaudio.extraConfig = ''
      load-module module-native-protocol-unix auth-group=qemu-libvirtd socket=/tmp/pulse-socket
    '';
  };
}
