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
    lock = [(lib.getExe' pkgs.systemd "systemctl") "--user" "start" "niri-lock.service"];
    lockSession = pkgs.writeShellScript "niri-lock" ''
      # Report readiness only after Niri confirms the lock. The locker remains the main PID.
      exec ${lib.getExe pkgs.configured.swaylock} --ready-fd 3 3> >(
        if IFS= read -r ready; then
          exec ${lib.getExe' pkgs.systemd "systemd-notify"} --ready
        fi
      )
    '';
    dunst = import ../../../../../../user/wrapped/dunst {inherit pkgs lib config launcher;};
    polkit = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
    niri = pkgs.unstable.callPackage ../../../../../../user/wrapped/niri {
      inherit pkgs lib config terminal launcher integrated;
      lockCommand = lock;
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
        test -x ${lib.getExe niri.sidebar}
        test -x ${lib.escapeShellArg (builtins.head terminal.launch)}
        test -x ${polkit}
        ${lib.optionalString (barPackage != null) "test -x ${lib.getExe barPackage}"}
        ${lib.optionalString (!integrated) ''
          test -x ${lib.getExe launcher.package}
          test -x ${lib.getExe dunst}
          test -x ${lockSession}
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
        niri-sidebar =
          sessionService "Niri floating sidebar listener" [(lib.getExe niri.sidebar) "listen"]
          // {requisite = ["niri.service"];};
      }
      // lib.optionalAttrs (barPackage != null) {
        ${bar.name} =
          sessionService "Desktop status bar (${bar.name})" [(lib.getExe barPackage)]
          // lib.optionalAttrs (bar.name == "i3bar-river") {
            after = ["niri.service" "dunst.service"];
            unitConfig = {
              StartLimitIntervalSec = "1min";
              StartLimitBurst = 5;
            };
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
        # Independent of swayidle: restarting the idle monitor must not stop the locker.
        niri-lock = {
          description = "Niri session lock";
          # Leave an active lock in place during a configuration switch.
          restartIfChanged = false;
          requisite = ["niri.service"];
          after = ["niri.service"];
          partOf = ["graphical-session.target"];
          serviceConfig = {
            Type = "notify";
            NotifyAccess = "all";
            ExecStart = "${lockSession}";
            Restart = "on-failure";
            RestartSec = 2;
          };
        };
        niri-idle =
          lib.recursiveUpdate (sessionService "Niri idle and sleep locking" [
            (lib.getExe pkgs.swayidle)
            # Do not import timeouts or hooks left by another Wayland session.
            "-C"
            "/dev/null"
            "-w"
            "timeout"
            "600"
            (lib.escapeShellArgs lock)
            "before-sleep"
            (lib.escapeShellArgs lock)
            "lock"
            (lib.escapeShellArgs lock)
          ]) {
            # swayidle can exit successfully after a logind D-Bus disconnect.
            serviceConfig.Restart = "always";
          };
      };
  };
}
