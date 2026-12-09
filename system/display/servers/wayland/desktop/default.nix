{
  config,
  lib,
  pkgs,
  utils,
  shell,
  launcher,
  ...
}: let
  sessionService = description: argv: {
    inherit description;
    after = ["niri.service" "dbus.socket"];
    requires = ["dbus.socket"];
    partOf = ["graphical-session.target"];
    wantedBy = ["graphical-session.target"];
    serviceConfig = {
      ExecStart = utils.escapeSystemdExecArgs argv;
      Restart = "on-failure";
      RestartSec = 2;
    };
  };
in {
  environment.systemPackages = [shell launcher.package pkgs.ddcutil];

  systemd.user.services = {
    noctalia =
      sessionService "Desktop shell and notifications"
      [(lib.getExe shell)]
      // {
        path = [
          pkgs.ddcutil
        ];
      };

    vicinae =
      lib.recursiveUpdate
      (sessionService "Vicinae launcher" [(lib.getExe launcher.package) "server"])
      {
        path = [
          config.system.path
          "/etc/profiles/per-user/demiurge"
        ];
        # A launcher restart must not stop applications that it started.
        serviceConfig.KillMode = "process";
      };
  };

  laplace.display.checkCommands = [
    ''
      ${lib.getExe shell} config validate
      ${lib.getExe launcher.package} version
      test -r ${launcher.package.themeFile}
      test -x ${lib.getExe pkgs.configured.swaylock}
      test -x ${lib.getExe pkgs.pwvucontrol}
    ''
  ];
}
