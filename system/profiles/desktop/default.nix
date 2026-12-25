{
  lib,
  cluster,
  config,
  pkgs,
  inputs,
  ...
}: let
  inherit (lib) mkIf;
  inherit (builtins) elem;
  cfg = config.laplace.profiles;
  gnomeCfg = config.services.desktopManager.gnome;
  gnomeOwnsSchemas =
    gnomeCfg.enable
    || gnomeCfg.flashback.enableMetacity
    || gnomeCfg.flashback.customSessions != [];

  browser = ["zen"];

  torrentsEndpoint = cluster.endpoints.transmission.https or null;
  torrents = pkgs.writeShellApplication {
    name = "torrents";
    text = ''
      exec ${pkgs.transmission_4}/bin/transmission-remote ${lib.escapeShellArg "https://${torrentsEndpoint.domain}:${toString torrentsEndpoint.port}/transmission/"} "$@"
    '';
  };
  torrentsMimeTypes = ["x-scheme-handler/magnet" "application/x-bittorrent"];
  torrentsDesktopId = "torrents-add";
  torrentsDesktopItem = pkgs.makeDesktopItem {
    name = torrentsDesktopId;
    desktopName = "Add torrent to Apollo";
    exec = "torrents -a %u";
    mimeTypes = torrentsMimeTypes;
    noDisplay = true;
  };

  xdgAssociations = type: program: list:
    builtins.listToAttrs (
      map (e: {
        name = "${type}/${e}";
        value = program;
      })
      list
    );

  browserTypes =
    (xdgAssociations "application" browser [
      "json"
      "x-extension-htm"
      "x-extension-html"
      "x-extension-shtml"
      "x-extension-xht"
      "x-extension-xhtml"
      "xhtml+xml"
    ])
    // (xdgAssociations "x-scheme-handler" browser [
      "about"
      "chrome"
      "ftp"
      "http"
      "https"
      "unknown"
    ]);

  associations = builtins.mapAttrs (_: v: (map (e: "${e}.desktop") v)) (
    {
      "application/pdf" = ["org.pwmt.zathura-pdf-mupdf"];
      "text/html" = browser;
      "text/plain" = ["Helix"];
      "inode/directory" = ["yazi"];
      # The full entry is org.telegram.desktop.desktop.
      "x-scheme-handler/tg" = ["org.telegram.desktop"];
      "x-scheme-handler/tonsite" = ["org.telegram.desktop"];
    }
    // browserTypes
    // lib.optionalAttrs (torrentsEndpoint != null) (lib.genAttrs torrentsMimeTypes (_: [torrentsDesktopId]))
  );
in {
  config = mkIf (elem "desktop" cfg) {
    laplace.harden = lib.mkDefault ["malloc" "kernel"];
    # Byte limits replace the ratio defaults, which scale with RAM; bounded
    # writeback bursts keep the session responsive during large writes.
    boot.kernel.sysctl = {
      "vm.dirty_background_bytes" = lib.mkDefault 67108864;
      "vm.dirty_bytes" = lib.mkDefault 268435456;
    };
    # Keep Nix background work out of the interactive session's way.
    nix = {
      daemonCPUSchedPolicy = "batch";
      daemonIOSchedClass = "idle";
      # Fewer concurrent builds lower memory peaks; each build still uses
      # all cores, so up to 4 x nproc compiler threads remain possible.
      settings.max-jobs = lib.mkDefault 4;
    };
    # IO priority classes need a priority-aware scheduler; none ignores them.
    hardware.block.defaultScheduler = lib.mkDefault "mq-deadline";
    # Permit Zotero LAN synchronisation and discovery.
    networking.firewall = {
      allowedTCPPorts = [23319];
      allowedUDPPorts = [23319];
    };
    systemd = {
      # Root runs nix-collect-garbage directly, outside the daemon.
      services.nix-gc.serviceConfig = {
        CPUSchedulingPolicy = "idle";
        IOSchedulingClass = "idle";
      };
      # Setting a weight enables the cpu controller in app.slice, so each app
      # gets a fair share instead of competing thread by thread. Prefix
      # drop-ins also apply to transient scopes (systemd >= 253).
      user.units = lib.genAttrs ["app-.scope" "app-.service"] (n: {
        overrideStrategy = "asDropin";
        text = ''
          [${
            if lib.hasSuffix ".scope" n
            then "Scope"
            else "Service"
          }]
          CPUWeight=100
        '';
      });
      user.services = {
        syncthing = {
          enable = true;
          description = "Syncthing";
          wantedBy = ["default.target"];
          unitConfig.PartOf = ["default.target"];
          # Background sync yields to the session.
          serviceConfig = {
            Nice = 10;
            CPUSchedulingPolicy = "batch";
            IOSchedulingClass = "idle";
            CPUWeight = 20;
          };

          script = ''
            ${lib.getExe pkgs.syncthing} serve \
              --no-browser \
              --no-restart
          '';
        };
        headroom = {
          description = "Headroom proxy";
          after = ["network.target"];
          wantedBy = ["default.target"];
          environment.HEADROOM_KOMPRESS_WARMUP = "0";

          serviceConfig = {
            ExecStart = "${lib.getExe' pkgs.configured.headroom "headroom"} proxy --port 8787";
            Restart = "on-failure";
          };
        };
      };
    };

    fonts.packages = with pkgs; [
      atkinson-hyperlegible-next
      noto-fonts
      noto-fonts-color-emoji
      noto-fonts-cjk-sans
      terminus_font
      literata
      et-book
      sf-pro
      georgia-fonts
      newcomputermodern

      nerd-fonts.iosevka
      inputs.iosevka-cadmus.packages.${pkgs.stdenv.hostPlatform.system}.iosevka-cadmus-nerd-font
      inputs.iosevka-cadmus.packages.${pkgs.stdenv.hostPlatform.system}.iosevka-cadmus-emacs-nerd-font
    ];

    fonts.fontconfig.localConf =
      # xml
      ''
        <?xml version="1.0"?>
        <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
        <fontconfig>
          <selectfont>
            <rejectfont>
              <pattern>
                <patelt name="family">
                  <string>IosevkaCadmus Nerd Font</string>
                </patelt>
                <patelt name="fontwrapper">
                  <string>WOFF2</string>
                </patelt>
              </pattern>
            </rejectfont>
          </selectfont>
        </fontconfig>
      '';
    services = {
      fwupd.enable = lib.mkDefault true;
      pcscd.enable = true;
      # GNOME compiles these overrides into its schema directory.
      # Other sessions use the override package below.
      desktopManager.gnome.extraGSettingsOverrides = ''
        [org.gnome.desktop.interface]
        font-hinting='slight'
        font-antialiasing='grayscale'
      '';
      # A graphical interface is necessary for OpenSnitch connection prompts.
      # Do not enable it on headless servers.
      opensnitch.enable = true;
      seatd = {
        enable = true;
        group = "wheel";
      };
      logind = {
        settings.Login = {
          HandleLidSwitch = "suspend";
          HandleLidSwitchExternalPower = "hibernate";
          HandlePowerKey = "poweroff";
          HibernateDelaySec = 600;
          SuspendState = "mem";
        };
      };
      libinput = {
        enable = true;
        mouse = {
          accelProfile = "flat";
          accelSpeed = "0.75";
          naturalScrolling = true;
        };
        touchpad = {
          naturalScrolling = true;
          accelProfile = "flat";
          accelSpeed = "0.75";
        };
      };
      gnome.gnome-keyring.enable = true;
      dbus = {
        packages = with pkgs; [
          dconf
          gcr
          udisks2
        ];
        implementation = "broker";
        enable = true;
      };
    };
    environment = {
      sessionVariables = let
        gsettingsOverrides = pkgs.gnome.nixos-gsettings-overrides.override {
          inherit (gnomeCfg) extraGSettingsOverrides extraGSettingsOverridePackages;
        };
      in {
        PYTORCH_ROCM_ARCH = "gfx1030";
        HSA_OVERRIDE_GFX_VERSION = "10.3.0";
        HCC_AMDGPU_TARGET = "gfx1030";
        GTK_USE_PORTAL = "1";
        XDG_CURRENT_DESKTOP = "dwl";
        # GNOME and Flashback set this variable when enabled.
        # The schema subdirectory differs from the override package name.
        NIX_GSETTINGS_OVERRIDES_DIR =
          mkIf (!gnomeOwnsSchemas)
          "${gsettingsOverrides}/share/gsettings-schemas/nixos-gsettings-overrides/glib-2.0/schemas";
      };
      systemPackages = [pkgs.xdg-utils pkgs.gsettings-desktop-schemas pkgs.pam_u2f] ++ lib.optionals (torrentsEndpoint != null) [torrents torrentsDesktopItem];
    };
    security = {
      # Use the Chromium sandbox for Electron applications.
      chromiumSuidSandbox.enable = true;
      unprivilegedUsernsClone = true;

      pam.services = {
        login.enableGnomeKeyring = true;
      };
    };
    xdg = {
      autostart.enable = true;
      icons.enable = true;
      mime = {
        enable = true;
        defaultApplications = associations;
      };
      sounds.enable = true;
      portal = {
        enable = true;
        config.common.default = "gtk";
        extraPortals = [pkgs.xdg-desktop-portal-gtk];
        config.dwl = {
          default = ["gtk"];
          "org.freedesktop.impl.portal.ScreenCast" = ["wlr"];
          "org.freedesktop.impl.portal.Screenshot" = ["wlr"];
        };
      };
    };
    hardware.i2c.enable = true;
    boot.kernelModules = ["i2c-dev"];
  };
}
