{
  inputs,
  lib,
  pkgs,
  config,
  ...
}: let
  # Unstable by default; entries pass stable picks explicitly.
  callPackage = pkgs.unstable.newScope {inherit pkgs lib config inputs;};
  desktop = config.laplace.desktop;
  terminal =
    (
      if desktop == null
      then lib.components.foot
      else desktop.term
    ).build {
      inherit pkgs lib;
      foot = pkgs.configured.foot;
    };
  overlay = _final: _prev: let
    guiPackage = package:
      (package.extendModules {
        modules = [
          {
            # NixPak's private /etc otherwise silently drops the system allocator.
            bubblewrap.bind.ro = lib.optional (config.environment.memoryAllocator.provider != "libc") [
              "${config.environment.etc."ld-nix.so.preload".source}"
              "/etc/ld-nix.so.preload"
            ];
          }
        ];
      }).config.env;
  in {
    configured = rec {
      ytsub = callPackage ./ytsub {inherit (pkgs.unstable) ytsub;};
      # Keep GPU builds out of ONNX Runtime and safetensors' Torch tests.
      headroom = callPackage ./headroom {inherit (pkgs.unstableCpu) python314Packages;};
      subtui = callPackage ./subtui {};
      opencode = callPackage ./opencode {};
      open-code-review = callPackage ./open-code-review {pkgs = pkgs.unstable;};
      delta = callPackage ./delta {};
      gh-dash = callPackage ./gh-dash {inherit delta;};
      direnv = callPackage ./direnv {
        inherit (pkgs.unstable) direnv;
        nix = config.nix.package;
        nix-direnv = pkgs.unstable.nix-direnv.override {nix = config.nix.package;};
      };
      tmux = callPackage ./tmux {};
      jjui = callPackage ./jjui {
        inherit jujutsu;
        inherit (pkgs.unstable) jjui;
      };
      wezterm = callPackage ./wezterm {inherit (pkgs.unstable) wezterm;};
      serena = callPackage ./serena {serena = inputs.serena.packages.${pkgs.stdenv.hostPlatform.system}.default;};
      pass = callPackage ./pass {};
      lazygit = callPackage ./lazygit {inherit (pkgs.scripts) generate-commit;};
      neomutt = callPackage ./neomutt {};
      zk = callPackage ./zk {};
      helix = callPackage ./helix {
        inherit (pkgs.unstable) helix;
        helixUnwrapped = pkgs.unstable.helix-unwrapped;
      };
      fzf = callPackage ./fzf {};
      bmm = callPackage ./bmm {};
      btop = callPackage ./btop {};
      irssi = callPackage ./irssi {};
      wikiman = callPackage ./wikiman {};
      river = callPackage ./river {};
      waybar = callPackage ./waybar {};
      dwl = callPackage ./dwl {};
      swaylock = callPackage ./swaylock {integrated = desktop != null && desktop.wm.name == "niri";};
      hyprland = callPackage ./hyprland {};
      vicinae = callPackage ./vicinae {inherit (pkgs) vicinae;};
      bibiman = callPackage ./bibiman {};
      sway = callPackage ./sway {};
      bibata-hyprcursor = callPackage ./bibata-hyprcursor {pkgs = pkgs.unstable;};
      jujutsu = callPackage ./jujutsu {};
      newsraft = callPackage ./newsraft {};
      fish = callPackage ./fish {
        inherit (pkgs) fish;
        inherit direnv;
      };
      fuzzel = callPackage ./fuzzel {inherit terminal;};
      bemenu = callPackage ./bemenu {};
      yambar = callPackage ./yambar {cacheDir = "/home/demiurge/.cache/dwl_info";};
      bash = callPackage ./bash {};
      ytfzf = callPackage ./ytfzf {};
      zathura = callPackage ./zathura {};
      dunst = callPackage ./dunst {};
      timewarrior = callPackage ./timewarrior {};
      xinit = callPackage ./xinit {};
      mpv = callPackage ./mpv {};
      foot = callPackage ./foot {};
      ani-cli = callPackage ./ani-cli {};
      taskwarrior = callPackage ./taskwarrior {};
      vdirsyncer = callPackage ./khal/vdirsyncer.nix {};
      taskwarrior-tui2 = callPackage ./taskwarrior-tui {};
      zen = guiPackage (callPackage ./zen {});
      vesktop = guiPackage (callPackage ./vesktop {});
      # Spotify's bundled CEF aborts with the system allocator preloaded.
      spicetify = (callPackage ./spicetify {}).config.env;
    };
  };
in {
  nixpkgs.overlays = [overlay];
}
