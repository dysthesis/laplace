# Laplace

A NixOS flake. It is a work-in-progress rewrite of my old configurations.

## Nix tooling

All hosts use the official Determinate NixOS module, constrained to major version 3.
Keep Determinate's own nixpkgs input pin so its binaries remain substitutable.
The module selects `nix.package`; Nixd manages `/etc/nix/nix.conf`, including lazy
trees, evaluator parallelism, its binary cache, and rotating signing keys.
Local `nix.settings` are written to the included `/etc/nix/nix.custom.conf`.
NixOS and binfmt supply host features and supported platforms; do not advertise
a CPU architecture globally.

`nix/overlays/nix-output-monitor.nix` backports the immutable upstream
[unknown activity/result fix](https://github.com/maralorn/nix-output-monitor/pull/321)
and makes `nh` use that monitor. Remove the backport once pinned nixpkgs includes it.

Deno uses the pinned unstable package for all consumers, including stable `yt-dlp`.
NixOS 26.05's GN cannot build V8 150's tool-input declarations. Remove the
override in `nix/pkgs/default.nix` when stable Deno builds with its pinned GN.

Keep unstable PyTorch unmodified so the ROCm build can use official substitutes.
Local Torch build-hook overrides change its derivation and force a source rebuild.

Headroom 0.45 requires OpenTelemetry API 1.45.2. The Python overlay updates the API
and matching contrib 0.66b2 together; SDKs, exporters and conventions inherit them.
The backport includes OTLP's split common/transport packages and
[Logfire 5.2](https://github.com/pydantic/logfire/releases/tag/v5.2.0) for MCP's tracing checks.

The configured direnv wrapper owns `DIRENV_CONFIG`, loads nix-direnv, and pins its
Nix executable to `config.nix.package`, including generated shell hooks.
It leaves `XDG_CONFIG_HOME` unchanged; fish needs no separate direnv configuration.
After switching the system, restart fish and run `direnv reload`.

Garbage collection intentionally retains the daily `--delete-older-than 7d`
policy, including old profile generations. Nixd's background collector is disabled
in `/etc/determinate/config.json` so only one collector is scheduled.

### Wrapper source pins

Use `user/wrapped/npins/` for upstream source trees that wrappers update
independently of nixpkgs. Flake inputs stay in `flake.lock`. Keep one-off
assets and compatibility pins next to the derivations that explain them.

Run these commands from the dev shell (`nix develop`):

```sh
just pins                 # List pins
just pins preview bmm     # Omit the name to preview all updates
just pins update bmm       # Write one update to sources.json
just pins verify bmm      # Check the pinned source hash
nix build --no-link .#nixosConfigurations.deimos.pkgs.configured.bmm
```

Review the diff in `user/wrapped/npins/sources.json` before committing. A
source update can also require a new `cargoHash` or `vendorHash`, or changes
to local patches. To add a GitHub release pin at a known tag, use
`just pins run add github OWNER REPO --at TAG`. If the repository name differs
from the wrapper name, add `--name WRAPPER`.

## Design

### Base memory policy

Firmware updates are enabled by default only in the desktop profile. Physical
headless hosts can opt in with `services.fwupd.enable = true`; guests otherwise
avoid fwupd's daemons and RAM-backed metadata caches.

Kernel allocation profiling is disabled early with
`sysctl.vm.mem_profiling=never`, avoiding unused tracking metadata. Debugging with
`/proc/allocinfo` requires booting without that parameter; PSI and kernel
memory-safety checks remain enabled.

systemd-oomd defaults off because no monitored cgroups are configured. Enable
`systemd.oomd.enable` alongside any future `ManagedOOM*` policy; Proxmox guests
retain earlyoom, and kernel OOM handling is unchanged.

Ephemeral roots remain tmpfs. Both journal paths default to a 32 MiB storage
budget: `SystemMaxUse` governs `/var/log/journal` even on tmpfs, while
`RuntimeMaxUse` governs `/run/log/journal`. Telemetry keeps its persistent journal
and 64 MiB/16 MiB limits. These budgets shorten local history, are not process
memory limits, and can be exceeded by active journal files.

The desktop Headroom proxy still starts at login on port 8787, but
`HEADROOM_KOMPRESS_WARMUP=0` defers its Kompress model until first use. Initial
requests may pass through uncompressed while the model loads in the background.
The model stays loaded afterward; other startup preloads remain unchanged.
Its Rust extension links against system Oniguruma and SQLite; the package declares
both libraries plus `pkg-config` and checks that `headroom._core` imports at build time.

### Service-first fleet

`cluster/inventory.nix` is the application authority: a declared
`laplace.services.<name>.host` selects a deployable server and defaults enabled;
an absent entry deploys nothing. Recipes own the application plus its state and
secret consumers, proxy/DNS/access contributions and placement-dependent clients.
`hosts/` retains machine identity, hardware/storage provisioning and network
facilities. NixOS and Colmena share the validated model and module arguments.

Inspect it with `nix eval --json .#laplace`. `just deploy` selects all deployable
`@server` nodes, including nodes with no active applications. Build the full
selection before this cutover or a stateful relocation: `just deploy build`.

Disabling is not deleting data; moving is not copying data. Shared HTTPS is not
vhost isolation, and Colmena activation is not a fleet transaction. See the
[cluster operator guide](docs/cluster.md) for dependencies, validation, rollout,
secret preparation, decommissioning and relocation.

### Desktop composition

Configure `laplace.desktop` directly in the host's `config.nix`. It is a normal
NixOS option; a non-null value requires `"desktop"` in `laplace.profiles`.
Deimos and Phobos select their components explicitly. Deimos uses:

```nix
{lib, ...}: {
  laplace.profiles = ["desktop"];
  laplace.desktop = with lib.components; {
    server = wayland;
    wm = niri;
    term = foot;
    bar = i3bar-river;
    launcher = fuzzel;
  };
}
```

`lib.components` contains ordinary component records, not installed packages.
They construct packages using the host's existing `pkgs`; NixOS and Colmena still
share host modules and overlays. There are no presets or separate host-selection
file. The component definitions are in `system/display/components.nix`; importing
a provider directly also works, for example
`wm = import ../../system/display/servers/wayland/compositors/niri;` from a host
directory.

The `server`, `wm` and `term` fields are required, including for legacy desktops
without a terminal-consuming user. Validation checks terminal metadata without
invoking its package builder. `shell`, `bar` and `launcher` default to null, but a
selected WM may require them:

| Configuration                                | Component choices beyond `server = wayland; term = foot;`               |
| -------------------------------------------- | ----------------------------------------------------------------------- |
| Niri with Noctalia                           | `wm = niri; shell = noctalia; launcher = vicinae;`                      |
| Niri with Noctalia and external Waybar       | Add `bar = waybar;` to the row above                                    |
| Standalone Niri                              | `wm = niri; bar = i3bar-river; launcher = fuzzel;` (or `bar = waybar;`) |
| Existing custom Hyprland, Sway, River or dwl | Select that `wm`; leave shell, bar and launcher null                    |
| Existing XMonad                              | `server = xorg; wm = xmonad;` with shell, bar and launcher null         |

Waybar is a bar, not a replacement for Noctalia's notification, wallpaper and idle
services. `shell = noctalia; bar = waybar;` disables Noctalia's bars after saved
settings are applied, including per-monitor overrides. Other saved settings
remain effective and are not rewritten by the bar policy. Standalone Niri uses
Dunst, swaybg, a Polkit agent and swayidle. There is no independent notification
selector.

On Deimos, **Super+Space** (or **Super+R**) opens Fuzzel on Niri's focused
output. **Apps** in the bar opens the same launcher. Type to filter, press
**Enter** to launch or **Escape** to cancel. **Super+Enter** opens Foot.
The bar labels workspace indices per monitor: blue means keyboard focus,
dark blue means visible on the other output, and a dim final number is the
spare workspace. Click a number or scroll over the workspace labels to switch
on that output. Scroll over audio to adjust it, right-click to mute, or
left-click to open the mixer. Click the bell to recall a notification and
right-click to toggle Do Not Disturb (**Super+N** / **Super+Shift+N** from
the keyboard). Right-click a notification to select one of its actions in
Fuzzel. Click the network indicator for address details.

**Super+Ctrl+L** locks the session; it also locks after ten minutes idle and
before sleep. **Super+Shift+E** asks before logging out. **Super+Shift+/** opens
the shortcut overlay. **Super+Tab** returns to the previous workspace;
**Super+Ctrl+, / .** moves the current workspace to the other monitor.
i3bar-river has no system tray, and this setup does not record clipboard
history. External monitor brightness remains a monitor control; the
brightness keys act on supported backlight devices.

After switching generations, log out of dwl before starting Niri. Check on
Deimos in this order:

1. Open Fuzzel from each monitor, cancel it, and launch a regular and a
   terminal application. Repeated launcher presses should not open duplicates.
2. Click and scroll workspaces on the monitor without keyboard focus. Unplug
   and reconnect each monitor, and check the workspace indicators and bar on
   both. Try single wheel detents as well as a touchpad. Check that fullscreen
   hides the bar and that it returns afterwards.
3. Change the default audio output, scroll the volume, and check mute and the
   mixer. Check notification actions, history and Do Not Disturb.
4. Lock and unlock on both monitors, then check sleep/resume, screen sharing,
   a graphical authentication prompt, and logout/re-login. Check that the lock
   remains usable if the idle monitor restarts while the session is locked.

Only the Foot terminal adapter is currently implemented; Ghostty is not a
selectable component yet. Integrated Niri requires Vicinae's application and
clipboard-history operations, while standalone Niri uses Fuzzel. Unsupported
component roles/combinations and mismatched server/WM protocols are rejected.
Legacy compositor bindings retain their own defaults and startup mechanisms;
they do not acquire native Sway integration or new cross-component support.
Independent configured Foot uses and WezTerm `imgcat` remain available.
Terminal launch arguments remain literal when Fuzzel starts terminal applications.

Component selection follows ordinary NixOS option priorities. To replace a
complete selection from another module, wrap the complete component record in
`lib.mkForce`.
The schema imports stay static; only selected component functions contribute
configuration. This avoids a `config`-dependent import graph or a second evaluator.

`config.laplace.wm` is a typed, read-only **result**, not a selection option. It is
either null or `{ protocol; login; logout; }`, with `logout = null` where no
external control operation is consumed. Operations are non-empty argument
vectors with an absolute executable, not shell command strings. Equal operation
declarations coalesce; conflicting vectors are rejected rather than concatenated.
Bash uses the
complete login vector under the existing desktop-profile, empty-`DISPLAY`, VT1
guard. It adds no compositor flags. Niri supplies configured `niri-session` for
the login context; native Niri integration owns environment import, waiting and
shutdown. Session components wait for Niri's native readiness notification before
using its imported display and IPC environment. Noctalia receives raw Niri logout
IPC separately to avoid a configured Niri/Noctalia dependency cycle.

Configured login and interactive shells are registered in `/etc/shells`, retaining
Polkit's shell validation. Vicinae keeps launched applications alive across a
launcher restart; its private extension runtime exits when the server's IPC pipe
closes, so that runtime cannot leak into the next session.

`laplace.desktop = null` (the default) contributes no managed session or
session-bound services. Use `lib.mkForce null` to disable a selection defined by
another module. Shared desktop-profile services and GTK portals remain; Chaos's
upstream GNOME installer is an external desktop, not a headless host. Null
selection does not remove home data, independent packages or previous generations.
`laplace.wm` remains read-only and cannot be used to override provider selection.

Build before activation:

```sh
nix build --no-link --no-write-lock-file \
  .#checks.x86_64-linux.desktop-stack \
  .#checks.x86_64-linux.niri-config \
  .#checks.x86_64-linux.fuzzel-terminal \
  .#checks.x86_64-linux.mk-wrapper
nix build --no-link --no-write-lock-file \
  .#nixosConfigurations.deimos.config.system.build.toplevel \
  .#nixosConfigurations.phobos.config.system.build.toplevel
```

The graphical VM also needs KVM and an EGL render node. With an `opengl` builder
that exposes `/dev/dri`, build `.#checks.x86_64-linux.desktop-session`.
Without such a sandbox, run the same driver as an unprivileged user with render
node access; it controls only its disposable guest:

```sh
nix build --no-write-lock-file --out-link /tmp/laplace-desktop-session \
  .#checks.x86_64-linux.desktop-session.driver
proof=$(mktemp -d /tmp/laplace-desktop-session.XXXXXX)
mkdir -m 700 "$proof/runtime"
XDG_RUNTIME_DIR="$proof/runtime" \
  /tmp/laplace-desktop-session/bin/nixos-test-driver -o "$proof"
```

From a running Niri terminal, the optional real-terminal regression uses disposable
notes, genuine Foot/Neovim/zk and a local bare Git remote; it does not activate a
generation or contact the user's note repository:

```sh
nix build --impure --out-link /tmp/laplace-terminal-check --expr '
  let f = builtins.getFlake (toString ./.);
  in import ./nix/tests/terminal-helpers.nix {
    pkgs = f.nixosConfigurations.phobos.pkgs;
  }'
python3 nix/tests/terminal-helpers.py /tmp/laplace-terminal-check
```

Checks cover selected configuration validation, provider removal, service
ownership and operation boundaries. `fuzzel-terminal` launches a real terminal
application under a headless compositor, including literal quoting characters.
`desktop-session` boots a disposable graphical VM using the production display
modules, Phobos's component selection plus Waybar, and a test account/password.
It exercises the VT2 guard, VT1 login, environment import, logout/re-login,
notification ownership, Waybar title/workspace interactions, barless Noctalia
panels, launcher-restart application survival, graphical authentication,
lock/unlock and the GTK file-chooser portal.
Screenshots are retained in the check or driver output; the workstation is not
activated and production calendar credentials are unavailable to the VM.

VM acceptance does not establish physical GPU/monitor/input behaviour, hardware
authentication, suspend/resume or screencasting. An authorised desktop rollout
still needs saved work, a recovery console and the previous bootable generation.
A generation switch is not an atomic live desktop replacement; use logout/login
or reboot and roll back if the hardware-specific checks fail.

The existing Xorg/gungnir build limitation remains. Capture and journal helpers
still treat every non-zero terminal/editor result as cancellation; capture also
retains its existing note-creation error policy. Dependency extraction does not
repair or conceal those inherited limitations.

### Wrappers as configurations

Instead of symlinking configuration files to their appropriate directories, _e.g._ `~`, we instead

- package configuration files with Nix,
- place them on the `/nix/store`, and
- wrap our binaries to point them to their appropriate configuration files.

Almost all programs should support this. A notable exception is GTK, for which we still use symlinks.

For programs with sufficiently complex configurations, and/or a need to be portable, we separate their configurations into their own flakes. These are done for

- [Neovim](https://github.com/dysthesis/poincare),
- [tmux](https://github.com/dysthesis/daedalus), and
- [the Suckless suite](https://github.com/dysthesis/gungnir).

A notable advantage of this is that it leaves the home directory with almost purely just state. The use of this will be further explored below.

### Impermanence

This is the wiping of root at every reboot, which can be done by either

- placing root on tmpfs, or
- maintaining an 'empty' snapshot (with filesystems such as ZFS or BtrFS), and rolling back to it.

This results in our machines being stateless by default. To maintain state, we would

- maintain a persistence directory, _e.g._ `/nix/persist`),
- place it on an actual volume, and
- bind-mount paths for which we want to maintain state to it.

#### Reverse-impermanence

Unfortunately, [bind mounts incurs a non-trivial performance overhead](https://github.com/nix-community/impermanence/issues/248). This renders read and write speeds much slower.

Since this flake handles mostly desktop configurations, I would imagine this to be more an issue in the home directories, where the user would spend most of their time.

Fortunately, [as mentioned above](#wrappers-as-configuration) the use of wrappers as configuration renders the home directory to be comprised of almost entirely just state. As a result, we can simply place the entirety of `~` on its own drive, instead of a volatile tmpfs.

To eliminate unwanted state, we could instead mount tmpfs there. Some examples of paths we would want to do this for includes

- `~/.cache`,
- `~/.local`, and
- `~/.icons`.

We would therefore be able to minimise the performance overhead experienced in actual day-to-day use.
