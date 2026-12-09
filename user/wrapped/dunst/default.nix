{
  pkgs,
  lib,
  config,
  launcher ? null,
  ...
}: let
  inherit
    (lib)
    isBool
    isString
    ;
  inherit (lib.generators) toINI;
  inherit (lib.laplace.pkgs) mkWrapper;
  yesNo = value:
    if value
    then "yes"
    else "no";
  toDunstIni = toINI {
    mkKeyValue = key: value: let
      value' =
        if isBool value
        then (yesNo value)
        else if isString value
        then ''"${value}"''
        else toString value;
    in "${key}=${value'}";
  };
  palette = import ../../../system/display/servers/wayland/desktop/palette.nix;
  base = import ./config.nix {inherit config;};
  cfg =
    if launcher == null
    then base
    else
      base
      // {
        global =
          base.global
          // {
            origin = "top-right";
            width = 360;
            offset = "(12, 12)";
            font = "Atkinson Hyperlegible Next 10";
            frame_width = 1;
            frame_color = palette.border;
            separator_color = palette.border;
            highlight = palette.focus;
            transparency = 0;
            layer = "top";
            mouse_right_click = "context";
            dmenu = lib.escapeShellArgs (launcher.open ++ ["--dmenu" "--only-match" "--placeholder=Choose a notification action"]);
            browser = lib.getExe' pkgs.xdg-utils "xdg-open";
          };
        urgency_critical =
          base.urgency_critical
          // {
            foreground = palette.foreground;
            frame_color = palette.warning;
          };
      };
  dunstrc = pkgs.writeText "dunstrc" ''
    ${toDunstIni cfg}
  '';
in
  mkWrapper pkgs pkgs.dunst {addFlags = ["-config" dunstrc];}
