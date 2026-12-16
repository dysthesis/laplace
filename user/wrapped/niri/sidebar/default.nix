{
  pkgs,
  lib,
  niri-sidebar ? pkgs.unstable.niri-sidebar,
}: let
  configHome = pkgs.writeTextDir "niri-sidebar/config.toml" (builtins.readFile ./config.toml);
in
  pkgs.writeShellApplication {
    name = "niri-sidebar";
    text = ''
      : "''${XDG_RUNTIME_DIR:?niri-sidebar requires XDG_RUNTIME_DIR}"
      : "''${NIRI_SOCKET:?niri-sidebar requires a Niri session}"
      if [[ ! -S "$NIRI_SOCKET" ]]; then
        printf 'niri-sidebar: no socket at %s\n' "$NIRI_SOCKET" >&2
        exit 1
      fi

      # Window IDs belong to one compositor, not to the user's persistent cache.
      export XDG_CACHE_HOME="$XDG_RUNTIME_DIR/laplace/''${NIRI_SOCKET##*/}"
      if [[ "''${1:-}" == bar-status ]]; then
        state="$XDG_CACHE_HOME/niri-sidebar/state.json"
        if [[ ! -e "$state" ]]; then
          printf '%s\n' '{"text":"Sidebar","short_text":"Side","state":"Idle"}'
        elif ! ${lib.getExe pkgs.jq} -ce '
          if type != "object" or (.windows | type) != "array" then
            error("invalid sidebar state")
          elif .is_hidden == true then
            {text: "Sidebar hidden", short_text: "Side off", state: "Idle"}
          elif (.windows | length) > 0 then
            {text: "Sidebar", short_text: "Side", state: "Info"}
          else
            {text: "Sidebar", short_text: "Side", state: "Idle"}
          end
        ' "$state"; then
          # Upstream truncates and rewrites the file. Retry on the next refresh.
          printf '%s\n' '{"text":"Sidebar ?","short_text":"Side ?","state":"Warning"}'
        fi
        exit 0
      fi

      export XDG_CONFIG_HOME=${configHome}
      exec ${lib.getExe niri-sidebar} "$@"
    '';
  }
