{
  lib,
  pkgs,
}: let
  kdl = import ../../user/wrapped/niri/config/kdl.nix {inherit lib;};
  transforms = import ../../user/wrapped/niri/config/transforms.nix {inherit lib;};
  model = import ../../user/wrapped/niri/config/model.nix {inherit lib;};
  renderer = import ../../user/wrapped/niri/config/render.nix {inherit lib;};
  terminal = import ../../user/wrapped/foot/operations.nix {
    inherit pkgs lib;
    foot = pkgs.configured.foot;
  };
  launcher = integrated:
    import (
      if integrated
      then ../../system/display/launchers/vicinae.nix
      else ../../system/display/launchers/fuzzel.nix
    ) {inherit pkgs lib;};
  rejects = value: !(builtins.tryEval (builtins.deepSeq value true)).success;
  valid = {
    binds = [{combo = "Mod+A";}];
    outputs = [{name = "eDP-1";}];
  };
  sidebar = import ../../user/wrapped/niri/sidebar {
    inherit lib pkgs;
    niri-sidebar = pkgs.writeShellScriptBin "niri-sidebar" ''
      printf '%s\n' "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$@"
    '';
  };
  sidebarCommand = [(lib.getExe sidebar)];
  rendered = integrated:
    import ../../user/wrapped/niri/config {
      inherit lib pkgs terminal integrated sidebar;
      launcher = launcher integrated;
      lockCommand = [(lib.getExe' pkgs.systemd "systemctl") "--user" "start" "niri-lock.service"];
      shellCommand =
        if integrated
        then [(lib.getExe pkgs.noctalia)]
        else null;
      config.laplace = {
        hardware.monitors = [
          {
            name = "eDP-1";
            width = 2256;
            height = 1504;
            refreshRate = 60.0;
            scale = 1;
            primary = true;
            pos = {
              x = 0;
              y = 0;
            };
          }
        ];
      };
    };

  boundaryArgs = ["two words" "" "quote'\"\\$;\n"];
  boundaryCommand =
    [(lib.getExe pkgs.python3) "-c" "import sys; assert sys.argv[1:] == ${builtins.toJSON boundaryArgs}"]
    ++ boundaryArgs;
  clipboardCommand = (launcher true).clipboard;
  context = {
    integrated = true;
    palette = import ../../system/display/servers/wayland/desktop/palette.nix;
    terminalAppId = terminal.appId;
    monitors = [];
    deps = {
      terminal = terminal.launch;
      sidebar = sidebarCommand;
      launcher = boundaryCommand;
      clipboard = clipboardCommand;
      noctalia = [(lib.getExe pkgs.noctalia)];
      brightnessctl = [(lib.getExe pkgs.brightnessctl)];
      wpctl = [(lib.getExe' pkgs.wireplumber "wpctl")];
      xwaylandSatellite = lib.getExe pkgs.xwayland-satellite;
    };
  };
  integratedModel = model.mkModel context;
  standaloneContext =
    context
    // {
      integrated = false;
      deps =
        context.deps
        // {
          sessionLock = ["/systemctl" "--user" "start" "niri-lock.service"];
          dunstctl = ["/dunstctl"];
          playerctl = ["/playerctl"];
        };
    };
  standaloneModel = model.mkModel standaloneContext;
  binding = model': combo:
    lib.findFirst (bind: bind.combo == combo) (throw "Missing test binding ${combo}") model'.binds;
  bindCommand = combo: (builtins.head (binding integratedModel combo).actions).argv;
  standaloneCommand = combo: (builtins.head (binding standaloneModel combo).actions).argv;
  sidebarBinds = {
    "Mod+B" = ["toggle-window"];
    "Mod+Shift+B" = ["toggle-visibility"];
    "Mod+Ctrl+B" = ["focus" "next"];
    "Mod+Ctrl+Shift+B" = ["focus" "prev"];
    "Mod+Alt+B" = ["flip"];
    "Mod+Alt+Shift+B" = ["reorder"];
  };
  terminalPattern = appId: let
    standalone = model.mkModel (standaloneContext // {terminalAppId = appId;});
    rule = builtins.head standalone.windowRules;
  in
    (builtins.head rule.matches).appId;
  noctalia = import ../../user/wrapped/noctalia/config.nix {
    inherit lib;
    config = {};
    launcherOpen = boundaryCommand;
    logout = boundaryCommand;
    barEnabled = false;
  };
in
  assert kdl.render [
    (kdl.statement {
      name = "escaped";
      args = ["quote\" slash\\ line\nreturn\rtab\t" ""];
      assign.active = true;
    })
  ]
  == "escaped \"quote\\\" slash\\\\ line\\nreturn\\rtab\\t\" \"\" active=true\n";
  assert rejects (kdl.render [
    (kdl.statement {
      name = "invalid";
      args = [{}];
    })
  ]);
  assert rejects (kdl.render [
    {
      name = "inline";
      inline = true;
      children = [{name = "child";}];
    }
  ]);
  assert transforms.validateModel valid == valid;
  assert rejects (transforms.validateModel (valid // {binds = valid.binds ++ valid.binds;}));
  assert rejects (transforms.validateModel (valid // {outputs = valid.outputs ++ valid.outputs;}));
  assert (transforms.resolveAction {command = boundaryCommand;} {
    type = "spawn";
    command = "command";
    args = ["appended argument" ""];
  }).argv
  == boundaryCommand ++ ["appended argument" ""];
  assert lib.all (combo:
    bindCommand combo
    == sidebarCommand ++ sidebarBinds.${combo}
    && standaloneCommand combo == bindCommand combo
    && (binding integratedModel combo).options.repeat == false
    && (binding standaloneModel combo).options.repeat == false)
  (builtins.attrNames sidebarBinds);
  assert bindCommand "Mod+R" == boundaryCommand;
  assert bindCommand "Mod+Space" == boundaryCommand;
  assert bindCommand "Mod+V" == clipboardCommand;
  assert standaloneCommand "Mod+Space" == boundaryCommand;
  assert standaloneCommand "Mod+Ctrl+L" == ["/systemctl" "--user" "start" "niri-lock.service"];
  assert standaloneCommand "Mod+N" == ["/dunstctl" "history-pop"];
  assert standaloneCommand "Mod+Shift+N" == ["/dunstctl" "set-paused" "toggle"];
  assert (builtins.head (binding standaloneModel "Mod+Shift+E").actions).name == "quit";
  assert (builtins.head (binding standaloneModel "Mod+Ctrl+Comma").actions).name == "move-workspace-to-monitor-left";
  assert (builtins.head (binding standaloneModel "Mod+Ctrl+Period").actions).name == "move-workspace-to-monitor-right";
  assert (binding standaloneModel "XF86AudioMute").options.repeat == false;
  assert (binding standaloneModel "XF86AudioRaiseVolume").options."allow-when-locked";
  assert bindCommand "Mod+N" == [(lib.getExe pkgs.noctalia) "msg" "panel-toggle" "control-center" "notifications"];
  assert lib.all (
    clipboard:
      rejects (renderer.render (model.mkModel (context
        // {
          deps = context.deps // {inherit clipboard;};
        })))
  ) [null [] "" [""] ["relative-clipboard"] ["/clipboard" null] ["/clipboard" 1] ["/clipboard" ["nested"]]];
  assert builtins.match (terminalPattern "foot") "foot" != null;
  assert builtins.match (terminalPattern "foot") "foot.journal" == null;
  assert builtins.match (terminalPattern "foot.journal+[test]") "foot.journal+[test]" != null;
  assert builtins.match (terminalPattern "foot.journal+[test]") "footXjournal+[test]" == null;
    pkgs.runCommand "niri-config-check" {} ''
      NIRI_CONFIG=${rendered false} ${lib.getExe pkgs.niri} validate
      NIRI_CONFIG=${rendered true} ${lib.getExe pkgs.niri} validate
      (${noctalia.widget.apps.actions.left})
      ${(builtins.head noctalia.shell.session.actions).command}
      ${lib.getExe pkgs.python3} - ${lib.getExe sidebar} <<'PY'
      import json
      import os
      import socket
      import subprocess
      import sys
      import tempfile
      import tomllib
      from pathlib import Path

      with tempfile.TemporaryDirectory(prefix="sidebar-", dir="/tmp") as directory:
          runtime = Path(directory)
          env = dict(os.environ, XDG_RUNTIME_DIR=directory, XDG_CACHE_HOME="/unused")
          command = [sys.argv[1], "focus", "prev"]

          def status():
              return json.loads(subprocess.check_output(
                  [sys.argv[1], "bar-status"], env=env, text=True,
              ))

          for name in ("first.sock", "second.sock"):
              path = runtime / name
              env["NIRI_SOCKET"] = str(path)
              with socket.socket(socket.AF_UNIX) as fixture:
                  fixture.bind(str(path))
                  config_home, cache_home, *args = subprocess.check_output(
                      command, env=env, text=True,
                  ).splitlines()
                  assert status()["state"] == "Idle"
                  state = Path(cache_home) / "niri-sidebar/state.json"
                  state.parent.mkdir(parents=True)
                  state.write_text('{"windows":[{"id":1}],"is_hidden":false}')
                  assert status()["state"] == "Info"
                  state.write_text('{"windows":[{"id":1}],"is_hidden":true}')
                  assert status()["text"] == "Sidebar hidden"
                  state.write_text('{')
                  assert status()["state"] == "Warning"
              assert args == ["focus", "prev"]
              assert Path(cache_home) == runtime / "laplace" / name
              with (Path(config_home) / "niri-sidebar" / "config.toml").open("rb") as f:
                  config = tomllib.load(f)
              assert config["interaction"]["position"] == "right"
              assert not config["interaction"]["sticky"]
              assert config["interaction"]["focus_peek"] == (
                  config["geometry"]["width"] + config["margins"]["right"]
              )
          env["NIRI_SOCKET"] = str(runtime / "missing.sock")
          failed = subprocess.run(command, env=env, capture_output=True, text=True)
          assert failed.returncode != 0 and "no socket at" in failed.stderr
      PY
      NIRI_SOCKET=/unused ${lib.getExe pkgs.python3} - ${../../user/wrapped/niri/scripts/niri-swallow.py} 'terminal.with+[literal]' <<'PY'
      import runpy
      import sys

      script = sys.argv.pop(1)
      ancestor_terminal = runpy.run_path(script)["ancestor_terminal"]
      parent = {"id": 1, "pid": 42, "app_id": sys.argv[1]}
      assert ancestor_terminal(42, {1: parent}, 2) == 1
      parent["app_id"] = "foot"
      assert ancestor_terminal(42, {1: parent}, 2) is None
      PY
      touch $out
    ''
