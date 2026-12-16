{
  lib,
  textTheme,
}: let
  palette = import ../../../system/display/servers/wayland/desktop/palette.nix;
in {
  theme =
    textTheme
    // {
      name = "laplace";
      additionalCss = builtins.readFile ./theme.css;
      # Text ships two remote fonts. Use the sandbox's local fontconfig instead.
      extraCommands = ''
        sed -i '/^[[:space:]]*@import url(/d' Themes/laplace/user.css
      '';
      # Keep the virtual list and rendered rows in sync. Two 1.5-line labels
      # fit in 44 px. Text's original patch targets the older xpui.js bundle.
      patches = {
        "xpui-modules.js_find_8008" = "(,\\w+=20,\\w+=)56(,\\w+=32,\\w+=8;function )";
        "xpui-modules.js_repl_8008" = "\${1}44\${2}";
      };
    };

  customColorScheme = lib.mapAttrs (_: lib.removePrefix "#") {
    inherit (palette) inset popup surface;
    main = palette.background;
    text = palette.foreground;
    subtext = palette.muted;
    accent = palette.focus;
    accent-active = palette.focus;
    accent-inactive = palette.border;
    banner = palette.foreground;
    border-active = palette.focus;
    border-inactive = palette.border;
    header = palette.muted;
    highlight = palette.focusShade;
    # Spotify uses this colour behind small foreground text.
    notification = palette.focusShade;
    notification-error = palette.urgent;
  };
}
