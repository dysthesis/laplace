{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  desktop = config.laplace.desktop;
  mkNixPak = inputs.nixpak.lib.nixpak {
    inherit lib;
    inherit pkgs;
  };
in
  mkNixPak {
    config = {sloth, ...}: let
      envSuffix = envKey: suffix: sloth.concat' (sloth.env envKey) suffix;
      cfg = let
        spicePkgs = inputs.spicetify.legacyPackages.${pkgs.stdenv.system};
      in
        {
          enabledExtensions = with spicePkgs.extensions; [
            keyboardShortcut
            oneko
          ];
        }
        // import ./theme.nix {
          inherit lib;
          textTheme = spicePkgs.themes.text;
        };
      spicetify = inputs.spicetify.lib.mkSpicetify pkgs cfg;
    in rec {
      app.package = spicetify;
      flatpak.appId = "dev.spicetify.Spicetify";

      dbus.enable = true;

      gpu = {
        enable = true;
        provider = "bundle";
      };

      dbus.policies = {
        "org.kde.StatusNotifierWatcher" = "talk"; # Show the system tray icon.
        "${flatpak.appId}" = "own";
        "org.mpris.MediaPlayer2.spotify" = "own"; # Spotify exits if it cannot own this name.
        "org.freedesktop.DBus" = "talk";
        "com.spotify.Client" = "own";
        "org.gtk.vfs.*" = "talk";
        "ca.desrt.dconf" = "talk";
        "org.freedesktop.portal.Desktop" = "talk";
        "org.freedesktop.portal.FileChooser" = "talk";
        "org.a11y.Bus" = "talk"; # Let accessibility tools connect.
      };

      fonts = {
        enable = true;
        fonts = config.fonts.packages;
      };

      locale.enable = true;
      etc.sslCertificates.enable = true;

      timeZone = {
        enable = true;
        provider = "bundle";
        zone = "Australia/Sydney";
      };

      bubblewrap = {
        network = true;
        shareIpc = true;
        sockets = {
          wayland = lib.mkDefault (desktop != null && desktop.server.protocol == "wayland");
          x11 = true;
          pulse = lib.mkDefault true;
        };
        bind = {
          ro = [
            sloth.xdgVideosDir
            sloth.xdgPicturesDir
            # Leave the system bus unmounted: Spotify goes offline if
            # NetworkManager reports local-only connectivity.
            "/etc/resolv.conf"
            (envSuffix "XDG_RUNTIME_DIR" "/doc")
            (sloth.concat' sloth.xdgConfigHome "/gtk-3.0")
            (sloth.concat' sloth.xdgConfigHome "/gtk-4.0")
            (sloth.concat' sloth.xdgConfigHome "/fontconfig")
          ];
          rw = [
            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/pipewire-0")
            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/speech-dispatcher")
            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/gnupg")
            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/pcscd")
            (envSuffix "XDG_RUNTIME_DIR" "/at-spi/bus")
            (envSuffix "XDG_RUNTIME_DIR" "/gvfsd")

            # Spotify keeps its login and profile here. Bubblewrap skips
            # binds to missing paths, so create them on the host first.
            (sloth.mkdir (sloth.concat' sloth.xdgCacheHome "/spotify"))
            (sloth.mkdir (sloth.concat' sloth.xdgConfigHome "/spotify"))

            (sloth.concat [
              (sloth.env "XDG_RUNTIME_DIR")
              "/"
              (sloth.envOr "WAYLAND_DISPLAY" "wayland-0")
            ])
          ];
          dev = ["/dev"];
        };

        tmpfs = ["/tmp"];
        env = {
          # Spotify's CEF needs XWayland in the dwl session.
          NIXOS_OZONE_WL = "q)";
          XDG_DATA_DIRS = lib.makeSearchPath "share" [
            pkgs.adwaita-icon-theme
            pkgs.shared-mime-info
          ];
          XCURSOR_PATH = lib.concatStringsSep ":" [
            "${pkgs.adwaita-icon-theme}/share/icons"
            "${pkgs.adwaita-icon-theme}/share/pixmaps"
          ];
        };
      };
    };
  }
