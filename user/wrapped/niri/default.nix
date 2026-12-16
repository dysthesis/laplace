{
  pkgs,
  lib,
  config,
  terminal,
  launcher,
  integrated,
  shellCommand,
  lockCommand,
  niri ? pkgs.niri,
  ...
}: let
  inherit (lib.laplace.pkgs) mkWrapper;
  sidebar = import ./sidebar {inherit pkgs lib;};
  configPath = import ./config {
    inherit pkgs lib config terminal launcher integrated shellCommand lockCommand sidebar;
  };
in
  (mkWrapper pkgs niri {
    set.NIRI_CONFIG = configPath;
    # `wrapProgram $out/bin/niri` cannot configure the session binary, session files or service files.
    postBuild = ''
      if [ -x "$out/bin/niri-session" ]; then
        wrapProgram $out/bin/niri-session \
          --set NIRI_CONFIG ${configPath}
      fi
      desktopFile="$out/share/wayland-sessions/niri.desktop"
      if [ -f "$desktopFile" ]; then
        if [ -L "$desktopFile" ]; then
          desktopTarget=$(readlink -f "$desktopFile")
          rm "$desktopFile"
          cp "$desktopTarget" "$desktopFile"
        fi
        substituteInPlace "$desktopFile" \
          --replace-fail 'Exec=niri-session' "Exec=$out/bin/niri-session"
      fi
      serviceFile="$out/share/systemd/user/niri.service"
      if [ -f "$serviceFile" ]; then
        if [ -L "$serviceFile" ]; then
          serviceTarget=$(readlink -f "$serviceFile")
          rm "$serviceFile"
          cp "$serviceTarget" "$serviceFile"
        fi
        substituteInPlace "$serviceFile" \
          --replace-fail 'ExecStart=${niri}/bin/niri --session' "ExecStart=$out/bin/niri --session"
      fi
    '';
  }).overrideAttrs (old: {
    passthru =
      (old.passthru or {})
      // {
        inherit (niri) providedSessions;
        inherit sidebar;
      };
  })
