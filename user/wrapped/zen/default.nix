{
  inputs,
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (pkgs.stdenv.hostPlatform) system;
  desktop = config.laplace.desktop;
  mkNixPak = inputs.nixpak.lib.nixpak {
    inherit (pkgs) lib;
    inherit pkgs;
  };
  wrapped = inputs.zen-browser.packages.${system}.default.override {
    extraPrefsFiles = [(pkgs.callPackage ./user-js.nix {})];
  };
  # Gecko takes its install dir from the resolved binary. wrapFirefox only
  # copies binaries named after the launcher (zen-beta), so Zen's real ones
  # stay links into the unwrapped package and the wrapper's prefs are ignored.
  zen = wrapped.overrideAttrs (old: {
    buildCommand =
      old.buildCommand
      + ''
        for f in zen zen-bin; do
          t="$out/lib/${wrapped.unwrapped.libName}/$f"
          cp --remove-destination "$(readlink -f "$t")" "$t"
        done
      '';
  });
in
  mkNixPak {
    config = {sloth, ...}: {
      app.package = zen;
      app.extraEntrypoints = [
        "/bin/zen-beta"
      ];
      flatpak.appId = "app.zen_browser.zen";
      etc.sslCertificates.enable = true;
      fonts = {
        enable = true;
        fonts = config.fonts.packages;
      };
      gpu.enable = true;
      locale.enable = true;
      dbus.policies = {
        "org.mozilla.*" = "own";
        "org.mpris.MediaPlayer2.firefox.*" = "own";
        "org.freedesktop.DBus" = "talk";
        "org.freedesktop.DBus.*" = "talk";
        "org.freedesktop.Notifications" = "talk";
        "org.freedesktop.ScreenSaver" = "talk";
        "org.freedesktop.portal" = "talk";
        "org.freedesktop.portal.*" = "talk";
        "org.freedesktop.NetworkManager" = "talk";
        "org.freedesktop.FileManager1" = "talk";
        "org.freedesktop.UPower" = "talk";
      };
      timeZone = {
        enable = true;
        provider = "bundle";
        zone = config.time.timeZone;
      };
      bubblewrap = {
        network = true;
        sockets = {
          wayland = lib.mkDefault (desktop != null && desktop.server.protocol == "wayland");
          x11 = lib.mkDefault (desktop != null && desktop.server.protocol == "x11");
          pulse = true;
        };
        bind = {
          dev = ["/dev"];
          rw = [
            (sloth.concat' sloth.xdgCacheHome "/fontconfig")
            (sloth.concat [
              (sloth.env "XDG_RUNTIME_DIR")
              "/"
              (sloth.envOr "WAYLAND_DISPLAY" "no")
            ])
            (sloth.concat' sloth.xdgCacheHome "/mesa_shader_cache")
            (sloth.mkdir (sloth.concat' sloth.xdgCacheHome "/zen"))

            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/gnupg")
            (sloth.concat' (sloth.env "XDG_RUNTIME_DIR") "/pcscd")

            (sloth.concat' sloth.xdgConfigHome "/zen")
            # Zen hardcodes ~/.zen; the mutable profile lives in XDG state.
            [
              (sloth.mkdir (sloth.concat' sloth.xdgStateHome "/zen"))
              (sloth.concat' sloth.homeDir "/.zen")
            ]
            (sloth.concat' sloth.homeDir "/Downloads")
            (sloth.concat' sloth.runtimeDir "/bus")
            (sloth.concat' sloth.runtimeDir "/dconf")
            (sloth.concat' sloth.runtimeDir "/doc")
            (sloth.mkdir (sloth.concat' sloth.xdgDownloadDir "/zen"))
          ];
          ro = [
            "/etc/localtime"
            (sloth.concat' sloth.xdgConfigHome "/gtk-2.0")
            (sloth.concat' sloth.xdgConfigHome "/gtk-3.0")
            (sloth.concat' sloth.xdgConfigHome "/gtk-4.0")
            (sloth.concat' sloth.xdgConfigHome "/dconf")
            [
              "${zen}/lib/firefox"
              "/app/etc/firefox"
            ]
          ];
        };

        env = let
          cursorPackage = pkgs.bibata-cursors;
          gtkPackage = pkgs.graphite-gtk-theme.override {
            tweaks = [
              "black"
              "rimless"
              "float"
            ];
          };
        in {
          GTK_USE_PORTAL = "1";
          XDG_DATA_DIRS = lib.makeSearchPath "share" [
            pkgs.shared-mime-info
            cursorPackage
            gtkPackage
          ];
          XCURSOR_PATH = lib.concatStringsSep ":" [
            "${cursorPackage}/share/icons"
            "${cursorPackage}/share/pixmaps"
          ];
        };
      };
    };
  }
