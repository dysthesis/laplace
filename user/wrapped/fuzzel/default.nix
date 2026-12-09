{
  pkgs,
  lib,
  config,
  terminal,
  ...
}: let
  inherit (lib.laplace.pkgs) mkWrapper;
  fontSize = config.laplace.display.fuzzel.fontSize;
  palette = import ../../../system/display/servers/wayland/desktop/palette.nix;
  colour = name: lib.removePrefix "#" palette.${name} + "ff";
  # Fuzzel parses desktop-entry syntax, not shell-escaped argument vectors.
  terminalCommand = pkgs.writeShellScript "fuzzel-terminal" ''
    exec ${lib.escapeShellArgs terminal.launch} "$@"
  '';
  configFile =
    {
      main = {
        terminal = "${terminalCommand}";
        font = "IosevkaCadmus Nerd Font:size=${toString fontSize}";
        placeholder = "Search applications";
        prompt = ''"› "'';
        layer = "overlay";
        anchor = "center";
        "icon-theme" = config.laplace.gtk.iconTheme.name or "Papirus";
        lines = 10;
        width = 52;
        "dpi-aware" = "no";
        "match-mode" = "fzf";
        "match-counter" = "yes";
        "render-workers" = 2;
        "match-workers" = 2;
        "horizontal-pad" = 18;
        "vertical-pad" = 14;
        "inner-pad" = 10;
      };

      colors = {
        background = colour "inset";
        text = colour "foreground";
        input = colour "foreground";
        prompt = colour "focus";
        placeholder = colour "muted";
        counter = colour "muted";
        match = colour "focus";
        selection = colour "focusShade";
        "selection-text" = colour "foreground";
        "selection-match" = colour "warning";
        border = colour "focus";
      };

      border = {
        width = 1;
        radius = 8;
        "selection-radius" = 4;
      };
    }
    |> lib.generators.toINI {}
    |> pkgs.writeText "fuzzel.ini";
in
  mkWrapper pkgs pkgs.fuzzel {addFlags = ["--config=${configFile}"];}
