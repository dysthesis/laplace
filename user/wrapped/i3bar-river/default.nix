{
  pkgs,
  lib,
  launcher,
  ...
}: let
  palette = import ../../../system/display/servers/wayland/desktop/palette.nix;
  bar = pkgs.i3bar-river.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./niri-workspaces.patch ./session-recovery.patch];
  });

  sidebar = lib.getExe (import ../niri/sidebar {inherit pkgs lib;});

  # Launch applications through the compositor so they survive a bar restart.
  spawn = argv: lib.escapeShellArgs ([(lib.getExe pkgs.unstable.niri) "msg" "action" "spawn" "--"] ++ argv);
  statusConfig = pkgs.writers.writeTOML "i3status-rust.toml" {
    icons.icons = "material-nf";
    theme = {
      theme = "native";
      overrides = {
        idle_fg = palette.foreground;
        info_fg = palette.focus;
        good_fg = palette.success;
        warning_fg = palette.warning;
        critical_fg = palette.warning;
      };
    };
    block = [
      {
        block = "custom";
        interval = "once";
        command = lib.getExe' pkgs.coreutils "true";
        shell = lib.getExe pkgs.bash;
        format = {
          full = " Apps ";
          short = " Apps ";
        };
        click = [
          {
            button = "left";
            cmd = spawn launcher.open;
          }
        ];
      }
      {
        block = "custom";
        # Read session state so changes from Niri shortcuts appear in the bar too.
        interval = 3;
        command = lib.escapeShellArgs [sidebar "bar-status"];
        shell = lib.getExe pkgs.bash;
        json = true;
        click = [
          {
            button = "left";
            cmd = lib.escapeShellArgs [sidebar "toggle-visibility"];
            sync = true;
            update = true;
          }
          {
            button = "right";
            cmd = lib.escapeShellArgs [sidebar "toggle-window"];
            sync = true;
            update = true;
          }
        ];
      }

      {
        block = "net";
        interval = 5;
        format = " $icon ";
        format_alt = {
          full = " $icon {$ssid |}{$ip |}";
          short = " $icon ";
        };
        inactive_format = " $icon Down ";
        missing_format = " Offline ";
      }
      {
        block = "sound";
        driver = "pipewire";
        format = " $icon {$volume |}";
        max_vol = 100;
        step_width = 5;
        click = [
          {
            button = "left";
            cmd = spawn [(lib.getExe pkgs.pwvucontrol)];
          }
        ];
      }
      {
        block = "notify";
        driver = "dunst";
        format = " $icon {$notification_count.eng(w:1) |}";
        click = [
          {
            button = "left";
            action = "show";
          }
          {
            button = "right";
            action = "toggle_paused";
          }
        ];
      }
      {
        block = "time";
        interval = 10;
        format = {
          full = " $timestamp.datetime(f:'%a %d %b  %R') ";
          short = " $timestamp.datetime(f:%R) ";
        };
      }
    ];
  };
  barConfig = pkgs.writers.writeTOML "i3bar-river.toml" {
    command = lib.escapeShellArgs [(lib.getExe pkgs.i3status-rust) "${statusConfig}"];
    font = "IosevkaCadmus Nerd Font 10";
    height = 28;
    position = "top";
    # Let fullscreen applications cover the panel.
    layer = "top";
    background = palette.inset;
    color = palette.foreground;
    separator = palette.border;
    separator_width = 1.0;
    tag_fg = palette.muted;
    tag_bg = palette.surface;
    tag_focused_fg = palette.background;
    tag_focused_bg = palette.focus;
    tag_urgent_fg = palette.background;
    tag_urgent_bg = palette.warning;
    tag_visible_fg = palette.foreground;
    tag_visible_bg = palette.focusShade;
    tag_inactive_fg = palette.dim;
    tag_inactive_bg = palette.inset;
    hide_inactive_tags = false;
    tags_r = 4.0;
    tags_margin = 4.0;
    tags_padding = 14.0;
    margin_left = 8;
    margin_right = 8;
    show_layout_name = false;
    show_mode = false;
    invert_touchpad_scrolling = false;
  };
in
  lib.laplace.pkgs.mkWrapper pkgs bar {
    addFlags = ["--config" "${barConfig}"];
    binPath = [pkgs.bash];
  }
