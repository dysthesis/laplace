{
  pkgs,
  lib,
  cluster,
  nixosConfigurations,
}: let
  components = lib.components;
  standaloneSelection = {
    server = components.wayland;
    wm = components.niri;
    term = components.foot;
    bar = components.waybar;
    launcher = components.fuzzel;
  };
  integratedSelection = {
    server = components.wayland;
    wm = components.niri;
    term = components.foot;
    shell = components.noctalia;
    launcher = components.vicinae;
  };
  swaySelection = {
    server = components.wayland;
    wm = components.sway;
    term = components.foot;
  };
  select = selected:
    nixosConfigurations.phobos.extendModules {
      modules = [{laplace.desktop = lib.mkForce selected;}];
    };
  standalone = select standaloneSelection;
  deimos = nixosConfigurations.deimos;
  externalBar = select (integratedSelection // {bar = components.waybar;});
  empty = select null;
  sway = select swaySelection;
  withoutDesktopProfile = (select integratedSelection).extendModules {
    modules = [{laplace.profiles = lib.mkForce [];}];
  };
  repeatedWm = nixosConfigurations.phobos.extendModules {
    modules = [{laplace.desktop.wm = components.niri;}];
  };
  conflictingWm = nixosConfigurations.phobos.extendModules {
    modules = [{laplace.desktop.wm.logout = args: components.niri.logout args ++ ["--skip-confirmation"];}];
  };
  legacyWithoutUser = selection:
    (select selection).extendModules {
      modules = [
        {
          laplace.users = lib.mkForce [];
          users.users.root.openssh.authorizedKeys.keys =
            nixosConfigurations.phobos.config.users.users.demiurge.openssh.authorizedKeys.keys;
        }
      ];
    };
  withoutTerminal = legacyWithoutUser (builtins.removeAttrs swaySelection ["term"]);
  rejected = host: !(builtins.tryEval (builtins.deepSeq host.config.laplace.desktop true)).success;
  managedUnits = host:
    lib.filter
    (name: builtins.elem name ["niri-idle" "niri-lock" "niri-sidebar" "niri-swallow" "noctalia" "vicinae" "polkit-gnome" "swaybg" "waybar" "i3bar-river" "dunst"])
    (builtins.attrNames host.config.systemd.user.services);
  noNiri = host:
    !host.config.programs.niri.enable
    && !(host.config.xdg.portal.config ? niri)
    && host.config.services.displayManager.sessionPackages == []
    && !(lib.any (package: (package.pname or package.name or "") == "niri-wrapped") host.config.systemd.packages);
  variants = {inherit standalone externalBar empty sway;};
in {
  fuzzel-terminal = import ./fuzzel-terminal.nix {inherit pkgs lib;};

  desktop-torrents = let
    https = cluster.manifest.endpoints.transmission.https;
    url = lib.escapeShellArg "https://${https.domain}:${toString https.port}/transmission/";
    hasTorrentClient = host: let
      inherit (host.config.environment) systemPackages;
      inherit (host.config.xdg.mime) defaultApplications;
      findPackage = name: lib.findSingle (package: package.name == name) null null systemPackages;
      script = findPackage "torrents";
      desktopItem = findPackage "torrents-add.desktop";
      scriptLines = lib.splitString "\n" script.text;
      desktopLines = lib.splitString "\n" desktopItem.text;
    in
      script
      != null
      && desktopItem != null
      && builtins.elem ''exec ${host.pkgs.transmission_4}/bin/transmission-remote ${url} "$@"'' scriptLines
      && lib.all (line: builtins.elem line desktopLines) [
        "Exec=torrents -a %u"
        "MimeType=x-scheme-handler/magnet;application/x-bittorrent"
        "NoDisplay=true"
      ]
      && defaultApplications."x-scheme-handler/magnet" == "torrents-add.desktop"
      && defaultApplications."application/x-bittorrent" == "torrents-add.desktop";
    withoutTransmission = deimos.extendModules {
      specialArgs.cluster = cluster.manifest // {endpoints = builtins.removeAttrs cluster.manifest.endpoints ["transmission"];};
    };
    inherit (withoutTransmission.config.xdg.mime) defaultApplications;
  in
    assert lib.all hasTorrentClient [deimos nixosConfigurations.phobos];
    assert !lib.any (package: builtins.elem package.name ["torrents" "torrents-add.desktop"]) withoutTransmission.config.environment.systemPackages;
    assert !(defaultApplications ? "x-scheme-handler/magnet") && !(defaultApplications ? "application/x-bittorrent");
      pkgs.writeText "desktop-torrents-contract" "pass";

  desktop-malloc = pkgs.runCommandCC "desktop-malloc" {} ''
    cat > aligned.cc <<'CPP'
    #include <cassert>
    #include <cstdint>
    #include <cstring>
    #include <initializer_list>
    #include <malloc.h>
    #include <new>

    int main() {
      for (auto size : {24u, 9000u}) {
        const auto alignment = std::align_val_t(size == 24 ? 64 : 8192);
        void *p = ::operator new(size, alignment, std::nothrow);
        assert(p && reinterpret_cast<uintptr_t>(p) % size_t(alignment) == 0);
        assert(malloc_usable_size(p) >= size);
        std::memset(p, 0x5a, size);
        ::operator delete(p, size, alignment);
      }
    }
    CPP
    $CXX -std=c++17 -O0 aligned.cc -o aligned
    cat > canary.c <<'C'
    #include <malloc.h>
    #include <stdlib.h>

    int main(void) {
      volatile unsigned char *p = malloc(16);
      if (!p) return 1;
      p[malloc_usable_size((void *)p)] ^= 1;
      free((void *)p);
    }
    C
    $CC -O0 canary.c -o canary
    export LD_PRELOAD="$(cat ${nixosConfigurations.deimos.config.environment.etc."ld-nix.so.preload".source})"
    ./aligned
    ELECTRON_RUN_AS_NODE=1 ${lib.getExe nixosConfigurations.deimos.pkgs.unstable.electron} \
      -e 'require("node:assert").strictEqual(Buffer.alloc(64, 42)[63], 42)'
    ${lib.getExe pkgs.python3} - <<'PY'
    import resource
    import signal
    import subprocess
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    result = subprocess.run(["./canary"], capture_output=True)
    assert result.returncode == -signal.SIGABRT, result
    PY
    touch "$out"
  '';

  desktop-stack = let
    validateHost = name: host:
      lib.optionalString (host.config.laplace.display.checkCommands != []) ''
        echo "validating ${name}"
        ${lib.concatStrings host.config.laplace.display.checkCommands}
      '';
  in
    assert rejected withoutDesktopProfile;
    assert rejected (select (swaySelection // {server = components.xorg;}));
    assert rejected (select (integratedSelection // {launcher = null;}));
    assert rejected (select (integratedSelection // {launcher = components.fuzzel;}));
    assert rejected (select (integratedSelection // {bar = components.i3bar-river;}));
    assert rejected (select (swaySelection // {bar = components.waybar;}));
    assert builtins.isString (legacyWithoutUser swaySelection).config.system.build.toplevel.drvPath;
    assert !(builtins.tryEval withoutTerminal.config.system.build.toplevel.drvPath).success;
    assert repeatedWm.config.laplace.wm.logout == nixosConfigurations.phobos.config.laplace.wm.logout;
    assert !(builtins.tryEval (builtins.deepSeq conflictingWm.config.laplace.wm true)).success;
    assert lib.all (
      argv: let
        host = nixosConfigurations.phobos.extendModules {
          modules = [{laplace.desktop.wm.logout = lib.mkForce (_: argv);}];
        };
      in
        !(builtins.tryEval (builtins.deepSeq host.config.laplace.wm true)).success
    ) [[] ["relative"] ["/niri" null] ["/niri" 1] ["/niri" ["nested"]]];
    assert empty.config.laplace.desktop == null;
    assert empty.config.laplace.wm == null && managedUnits empty == [] && noNiri empty;
    assert empty.config.laplace.display.checkCommands == [];
    assert empty.config.xdg.portal.config.common == nixosConfigurations.phobos.config.xdg.portal.config.common;
    assert noNiri sway && managedUnits sway == [];
    assert sway.config.laplace.wm.protocol == "wayland" && !sway.config.programs.sway.enable;
    assert managedUnits standalone == ["dunst" "niri-idle" "niri-lock" "niri-sidebar" "niri-swallow" "polkit-gnome" "swaybg" "waybar"];
    assert managedUnits deimos == ["dunst" "i3bar-river" "niri-idle" "niri-lock" "niri-sidebar" "niri-swallow" "polkit-gnome" "swaybg"];
    assert deimos.config.laplace.desktop.launcher.name == "fuzzel";
    assert deimos.config.systemd.user.services.i3bar-river.partOf == ["graphical-session.target"];
    assert deimos.config.systemd.user.services.i3bar-river.after == ["niri.service" "dunst.service"];
    assert deimos.config.systemd.user.services.i3bar-river.serviceConfig.Restart == "on-failure";
    assert deimos.config.systemd.user.services.i3bar-river.unitConfig.StartLimitBurst == 5;
    assert deimos.config.systemd.user.services.dunst.serviceConfig.BusName == "org.freedesktop.Notifications";
    assert deimos.config.systemd.user.services.niri-idle.partOf == ["graphical-session.target"];
    assert deimos.config.systemd.user.services.niri-idle.serviceConfig.Restart == "always";
    assert lib.hasInfix ''"-C" "/dev/null"'' deimos.config.systemd.user.services.niri-idle.serviceConfig.ExecStart;
    assert deimos.config.systemd.user.services.niri-lock.serviceConfig.Type == "notify";
    assert deimos.config.systemd.user.services.niri-lock.wantedBy == [];
    assert !deimos.config.systemd.user.services.niri-lock.restartIfChanged;
    assert deimos.config.systemd.user.services.niri-lock.partOf == ["graphical-session.target"];
    assert deimos.config.security.pam.services ? swaylock;
    assert lib.all (
      host: let
        listener = host.config.systemd.user.services.niri-sidebar;
        sidebar = host.config.programs.niri.package.sidebar;
      in
        listener.after
        == ["niri.service"]
        && listener.requisite == ["niri.service"]
        && listener.partOf == ["graphical-session.target"]
        && listener.wantedBy == listener.partOf
        && listener.serviceConfig.Restart == "on-failure"
        && listener.serviceConfig.ExecStart == ''"${lib.getExe sidebar}" "listen"''
    ) [deimos standalone externalBar nixosConfigurations.phobos];
    assert managedUnits externalBar == ["niri-sidebar" "niri-swallow" "noctalia" "polkit-gnome" "vicinae" "waybar"];
    assert externalBar.config.systemd.user.services.vicinae.serviceConfig.KillMode == "process";
    assert externalBar.config.systemd.user.services.noctalia.partOf == ["graphical-session.target"];
    assert !externalBar.config.systemd.user.services.niri.enableDefaultPath;
    assert lib.all (host: lib.all (assertion: assertion.assertion) host.config.assertions) (builtins.attrValues variants);
      pkgs.runCommand "desktop-configs" {} ''
        ${lib.concatStrings (lib.mapAttrsToList validateHost nixosConfigurations)}
        ${lib.concatStrings (lib.mapAttrsToList validateHost {inherit standalone externalBar;})}
        export HOME="$TMPDIR/home"
        export XDG_STATE_HOME="$TMPDIR/state"
        mkdir -p "$HOME"
        ${lib.getExe pkgs.python3} - \
          ${lib.escapeShellArg nixosConfigurations.phobos.config.systemd.user.services.noctalia.serviceConfig.ExecStart} \
          ${lib.escapeShellArg externalBar.config.systemd.user.services.noctalia.serviceConfig.ExecStart} <<'PY'
        import shlex
        import os
        from pathlib import Path
        import subprocess
        import sys
        import tomllib

        def export(command):
            return tomllib.loads(subprocess.check_output(
                shlex.split(command) + ["config", "export", "full"], text=True,
            ))

        original, replacement = [export(command) for command in sys.argv[1:]]
        assert original["bar"]["main"]["enabled"]
        assert not replacement["bar"]["main"]["enabled"]
        assert replacement["notification"]["enable_daemon"]
        assert replacement["wallpaper"]["enabled"]
        assert {k: v for k, v in original.items() if k != "bar"} == {
            k: v for k, v in replacement.items() if k != "bar"
        }
        settings = Path(os.environ["XDG_STATE_HOME"]) / "noctalia/settings.toml"
        settings.parent.mkdir(parents=True)
        saved = """[bar.main]
        enabled = true
        [bar.main.monitor."*"]
        enabled = true
        [bar.extra]
        enabled = true
        [shell]
        font_family = "Saved desktop font"
        """
        settings.write_text(saved)
        persisted = export(sys.argv[2])
        for name in persisted["bar"]["order"]:
            bar = persisted["bar"][name]
            assert not bar["enabled"], name
            assert all(not monitor["enabled"] for monitor in bar.get("monitor", {}).values()), name
        assert persisted["shell"]["font_family"] == "Saved desktop font"
        assert persisted["notification"]["enable_daemon"]
        assert persisted["wallpaper"]["enabled"]
        assert settings.read_text() == saved
        PY
        touch $out
      '';

  niri-config = import ./niri-config.nix {
    inherit lib;
    pkgs = nixosConfigurations.deimos.pkgs;
  };

  commit-tools = import ./commit-tools.nix {
    inherit lib;
    pkgs = nixosConfigurations.deimos.pkgs;
  };

  mk-wrapper = let
    argumentCheck = pkgs.writeShellScriptBin "argument check" ''
      test "$#" -eq 2
      test "$1" = "complex command"
      test "$2" = "--literal"
    '';
    wrapped = lib.laplace.pkgs.mkWrapper pkgs argumentCheck {
      program = "argument check";
      addFlags = ["complex command" "--literal"];
    };
    bashWrapped = lib.laplace.pkgs.mkWrapper pkgs pkgs.bash {};
  in
    assert bashWrapped.meta.outputsToInstall == ["out"];
      pkgs.runCommand "mk-wrapper-check" {} ''
        "${wrapped}/bin/argument check"
        test -e ${bashWrapped}/share/man/man1/bash.1.gz
        touch $out
      '';
}
