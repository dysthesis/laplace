{
  name = "niri";
  protocol = "wayland";
  logout = {
    pkgs,
    lib,
  }: [(lib.getExe pkgs.niri) "msg" "action" "quit"];
  configure = {
    pkgs,
    config,
    lib,
    utils,
    terminal,
    launcher,
    logout,
    bar,
    barPackage,
    shellPackage,
    ...
  }: let
    integrated = shellPackage != null;
    palette = import ../../desktop/palette.nix;
    lock = [(lib.getExe pkgs.configured.swaylock) "--daemonize"];
    dunst = import ../../../../../../user/wrapped/dunst {inherit pkgs lib config launcher;};
    polkit = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
    niri = pkgs.unstable.callPackage ../../../../../../user/wrapped/niri {
      inherit pkgs lib config terminal launcher integrated;
      shellCommand =
        if integrated
        then [(lib.getExe shellPackage)]
        else null;
    };
    sessionService = description: argv: {
      inherit description;
      # Native readiness follows import of the display and IPC environment.
      after = ["niri.service"];
      partOf = ["graphical-session.target"];
      wantedBy = ["graphical-session.target"];
      serviceConfig = {
        ExecStart = utils.escapeSystemdExecArgs argv;
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  in {
    environment.systemPackages = lib.optionals (!integrated) [launcher.package];
    laplace.gtk = {
      cssText = lib.mkDefault (import ../../desktop/gtk.nix palette);
      fontName = lib.mkDefault "Atkinson Hyperlegible Next 10";
      preferDark = lib.mkDefault true;
      cursor.size = lib.mkDefault 24;
    };
    laplace.wm = {
      protocol = "wayland";
      login = [(lib.getExe' niri "niri-session")];
      inherit logout;
    };
    laplace.display.checkCommands = [
      ''
        ${lib.getExe niri} validate
        test -x ${lib.escapeShellArg (builtins.head terminal.launch)}
        test -x ${polkit}
        ${lib.optionalString (barPackage != null) "test -x ${lib.getExe barPackage}"}
        ${lib.optionalString (!integrated) ''
          test -x ${lib.getExe launcher.package}
          test -x ${lib.getExe dunst}
          test -x ${builtins.head lock}
        ''}
      ''
    ];

    programs.niri = {
      enable = true;
      package = niri;
      useNautilus = false;
    };
    systemd.user.services =
      {
        polkit-gnome =
          sessionService "Polkit authentication agent" [polkit]
          // {
            after = ["niri.service" "dbus.socket"];
            requires = ["dbus.socket"];
          };
        niri-swallow = sessionService "Automatic terminal window swallowing" [
          (lib.getExe pkgs.python3)
          "${../../../../../../user/wrapped/niri/scripts/niri-swallow.py}"
          terminal.appId
        ];
      }
      // lib.optionalAttrs (barPackage != null) {
        ${bar.name} =
          sessionService "Desktop status bar (${bar.name})" [(lib.getExe barPackage)]
          // lib.optionalAttrs (bar.name == "i3bar-river") {
            after = ["niri.service" "dunst.service"];
          };
      }
      // lib.optionalAttrs (!integrated) {
        swaybg = sessionService "Wayland background" [(lib.getExe pkgs.swaybg) "-i" "${../../../../../../user/assets/wallpaper.png}" "-m" "fill"];
        dunst = lib.recursiveUpdate (sessionService "Dunst notification daemon" [(lib.getExe dunst)]) {
          after = ["niri.service" "dbus.socket"];
          requires = ["dbus.socket"];
          serviceConfig = {
            Type = "dbus";
            BusName = "org.freedesktop.Notifications";
          };
        };
        niri-idle = sessionService "Niri idle and sleep locking" [
          (lib.getExe pkgs.swayidle)
          "-w"
          "timeout"
          "600"
          (lib.escapeShellArgs lock)
          "before-sleep"
          (lib.escapeShellArgs lock)
          "lock"
          (lib.escapeShellArgs lock)
        ];
      };
  };
}
