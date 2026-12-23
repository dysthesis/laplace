# Apollo music — session handoff

## Resume here

Apollo is running. **Do not restore the VM or redeploy just to resume.** First
ask whether Eve’s picture now looks correct in Navidrome. Then decide whether
to prioritise the missing recordings or the unfinished privacy work. Historical
Aurral failures are not a list of files that are necessarily missing today.

## Access and deployed state

- Apollo is Proxmox VM **302** on **erebus**, LAN `10.0.20.86`, `vmbr0` with
  VLAN tag **20**. Headscale node **39** is tagged `tag:media`; its addresses
  are `100.64.0.19` and `fd7a:115c:a1e0::13`. Use `archon` for routine SSH.
  Ask before new root operations; past approvals were for specific tasks.
- From an owner device, `https://music.dysthesis.com/` serves Navidrome.
  `/request` redirects to stock Aurral 3.3.0 on the same hostname at HTTPS
  port 8443. `/lidarr/` and `/slskd/` keep their URL bases. `/tubifarry`
  redirects to Lidarr’s plugin page. Caddy uses Cloudflare DNS-01 via
  `10.0.20.1`, a 60-second delay and no local propagation precheck. The
  certificate authority still validates the challenge. Both ports were
  tested with certificate verification enabled.
- The owner created a Lidarr account. Forms authentication and the Caddy route
  were restored and tested: signed-out UI returned 302 to login; API returned 401. **No need to repeat the temporary SSH-tunnel setup.**
- Music flow: Aurral full-album request → Lidarr nightly 4.0.0.5292 →
  Tubifarry 2.4.0 → slskd → Lidarr import → Navidrome. Aurral sees the
  shared library as read-only `/library`; its own writable library is
  `/data/music`. Lidarr and Navidrome use host path `/srv/media/music`.
  The Lidarr plugin does not fulfil individual-track requests. Do not enable
  yt-dlp, managed slskd, another indexer or a lower quality cutoff without
  agreeing the desired behaviour. Prowlarr setup was deferred.
- See `hosts/apollo/README.md` for pairing instructions. Relevant Nix:
  `system/services/music/{default,cluster}.nix`, `cluster/{machines,access}.nix`
  and `hosts/apollo/default.nix`. The worktree has unrelated changes; do not
  reset or commit them. No commit or push was requested.

## Live repairs (not Nix changes)

**Eve:** Lidarr, Aurral and Navidrome identify the Japanese singer-songwriter
by MusicBrainz ID `66bdd1c9-d1c5-40b7-a487-5061fffbd87d`. No artist merge or
audio retagging was needed. Navidrome had cached the Philadelphia rapper’s
biography. Only the biography field was corrected and read back. Original:
`/nix/persist/metadata-repair-backups/navidrome-eve-08_acjpp.json` on Apollo.
An external metadata refresh can overwrite this cache correction.

Installed the artwork referenced by [Eve’s official profile](https://eveofficial.com/profile.html)
as `/srv/media/music/Eve/artist.jpg`, SHA-256
`e38a5ffa50d67a7937c5d0e9ab4ce51a113f1a4bca73c6ebfc168557e0f36aae`.
Navidrome prefers local artist art by default. File installation was verified;
browser rendering was not. If still wrong, inspect Navidrome’s selected artwork
source/cache before replacing the file or rescanning the whole library.

**Downloads:** Used Lidarr’s ManualImport API in **copy** mode with replacement
disabled. Original files remain under `/srv/media/downloads/soulseek`.
Do not purge the staging directory or force mismatches.

| Release                                  | Verified outcome / next decision                                                                                                                                                               |
| ---------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| VALORANT — Die for You                   | FLAC imported and indexed by Navidrome. Done.                                                                                                                                                  |
| Christopher Stracey — The Body           | 37/38 imported and indexed. The compressed audio stream of staged track 3, “O Holy Thoughts”, hashes identically to track 2; the filename is wrong. Seek a different copy of **track 3 only**. |
| Jorge Rivera-Herrans — EPIC: The Musical | Staged US release (39/40) is missing **disc 1, track 3, “Full Speed Ahead”**. Lidarr monitors another edition. No manual import or edition switch performed.                                   |
| K/DA — MORE                              | Navidrome already has the FLAC on _ALL OUT_. Staged one-track MP3 is not the monitored two-track single. No duplicate added.                                                                   |
| Unlike Pluto — JOLT                      | Staged file is tagged for _Fake Smiles, Real Memories_, not the single. Leave it staged until the owner chooses the edition.                                                                   |
| VALORANT — Villain (Take the Shot)       | Already indexed with VALORANT as track artist under the Barns Courtney album folder. Do not download a duplicate solely because Aurral reported failure.                                       |

Aurral snapshot **before repairs**: 502 completed, 966 failed track-level jobs.
Of the failures, 681 reported no release, 160 required a single-track source,
81 were import failures, 42 had no matching album, one had no configured
source and one was not detected after import. Multiple rows can describe a
single album failure. Counts are historical, not service health. Re-query
before acting; do not bulk-retry or rewrite job history. Navidrome, Lidarr,
slskd and Aurral were active after the repairs.

## Privacy follow-up

Lidarr and Prowlarr were deployed with `__LOG__ANALYTICSENABLED=false`;
both live service environments were verified. Navidrome declares
`EnableInsightsCollector = false`. These are runtime switches, **not**
build-time removal. Tubifarry has an independent Sentry initialiser and the
shipped DLL contains a Sentry DSN. Next: investigate a reproducible
telemetry-free Tubifarry build, verify the reporter is absent and test plugin
loading and slskd search/import before deploying. Do not just delete
`Sentry.dll` from a running .NET installation. The stock Aurral image and
other services have not been certified telemetry-free.

## Operating constraints

Keep keys, passwords, tokens and raw environments out of logs and chat. Prefer
read-only checks and narrow, reversible repairs. Ask before activation, new
root work, deletion, changing monitored editions or a resource-heavy build.
Previous authorised Apollo switches used `just deploy-one apollo switch`
with one Nix job and one core. Do not use the all-server deploy for Apollo
maintenance.

## Torrent server — pending implementation

Status (2026-12-12): designed, **not implemented**. A Codex run stopped at its
usage limit before it changed anything. No deploy was done or requested.

Verified on Apollo (read-only, as `archon`):

- qBittorrent 5.2.2 is active and its loopback API returns `[]`, so there are
  **no torrents to migrate**.
- `/srv/media` and `/nix/persist` share `/dev/vda3`: 127 GiB, 58 GiB free.
- `archon` cannot read `/srv/media/downloads` or qBittorrent's state.

Rationale, in short:

- **Transmission, not rtorrent.** Measured idle RSS with an empty profile:
  qBittorrent 65 MiB, Transmission 29 MiB, rtorrent 18 MiB. Closures:
  889, 209 and 72 MiB. rtorrent needs a front end (Flood or ruTorrent), which
  uses up the saving. Transmission's RPC lets the desktops do the work:
  `transmission-remote`, tremc, stig, Fragments.
- **Keep it on Apollo, not a new VM.** Hardlink imports need downloads and
  libraries on one filesystem.

Open decisions (defaults below; confirm before deploying):

- No RPC password. The tailnet grant plus Caddy's peer-address check control
  access, as for Suwayomi.
- Only `owner-device` gets access. Add `workstation` if desktops lack the
  owner role.
- Peer port 51413 opens only in Apollo's firewall. A router forward to
  10.0.20.86 is a manual, optional step.
- Video (Jellyfin, Sonarr, Radarr) is deferred. Plan disk and memory first:
  the VM has 4 GiB of RAM and 58 GiB free, with no GPU.

After implementation: apply the Headscale policy and DNS on Bifrost, then
`just deploy-one apollo switch` (one job, one core) and a desktop switch.

### Brief: replace qBittorrent on Apollo with a Transmission torrent server

Repository: /home/demiurge/Documents/Projects/laplace (NixOS flake). The worktree has many
uncommitted, unrelated changes. Do NOT reset, stash, commit, or revert anything you did not
write. Do NOT deploy, ssh, or run `just deploy*`. Do NOT edit sops secrets.

#### Objective

Apollo runs a headless Transmission daemon as a host-level service (not part of the music
service). Desktops control it remotely over the RPC API at `https://torrents.dysthesis.com`.
Apollo serves no web front end. qBittorrent is removed completely (it holds zero torrents;
verified live).

#### Design decisions (fixed; do not change them, report if one is impossible)

1. **New cluster service `transmission`**, following the Suwayomi pattern exactly:
   - Delete the WIP file `system/services/transmission/default.nix` (the owner's WIP draft, superseded by this design; it is a
     broken copy of the Tailscale module). Create `system/services/transmission/cluster.nix`
     modelled on `system/services/suwayomi/cluster.nix` (settings.domain, endpointNames,
     endpoints, resources, validate, activation, project).
   - Register `"transmission"` in `cluster/catalogue.nix`.
   - In `cluster/infrastructure-services.nix` add
     `transmission = { host = "apollo"; settings.domain = "torrents.dysthesis.com"; };`
     next to `suwayomi`.
   - In `cluster/access.nix` grant HTTPS to owner devices, next to the Suwayomi line:
     `++ https (role "owner-device") ["transmission"]` (merge with the existing suwayomi
     list if that is the local style).
   - `validate`: same condition as music (trusted tailnet server, `persistent` AND `media` storage)
     – copy from `system/services/music/cluster.nix`.

2. **Endpoints**:
   - `rpc`: tcp 9091, listenAddress `127.0.0.1`, scope `loopback`.
   - `https`: tcp 443, tailnet, `publishDNS = true`, `shared = "caddy"`, domain from settings
     (same shape as Suwayomi's).
   - `peer`: port 51413, listenAddress `0.0.0.0`, scope `lan` (same shape as music's
     `soulseek` endpoint). Transmission uses TCP and UDP on it; if the endpoint schema takes
     one protocol per endpoint, add `peer` (tcp) and `peer-udp` (udp) – follow whatever
     existing services do for TCP+UDP pairs (e.g. syncthing `transfer`/`transfer-quic`,
     adguard `dns`/`dns-tcp`).

3. **Daemon** (`services.transmission` in `project`):
   - `package = pkgs.transmission_4` (explicit; the module throws for older stateVersion).
   - `user` default (`transmission`); `group = "media-downloads"`. Declare
     `users.groups.media-downloads = {};` in this module too (music also declares it; attrset
     definitions merge). Check the module still creates the `transmission` user when group is
     non-default; if not, declare the user yourself with the fixed uid from `config.ids.uids.transmission`.
   - `openPeerPorts = true`, `openRPCPort = false`.
   - `downloadDirPermissions = "2770"`.
   - settings:
     - `download-dir = "/srv/media/downloads/torrents"`
     - `incomplete-dir-enabled = true`, `incomplete-dir = "/srv/media/downloads/torrents/.incomplete"`
     - `umask = "007"` (group rw for Lidarr hardlink imports, no world access)
     - `peer-port = 51413` taken from the endpoint, `peer-port-random-on-start = false`
     - `port-forwarding-enabled = false` (no UPnP/NAT-PMP; router forward is manual)
     - `rpc-bind-address` / `rpc-port` from the `rpc` endpoint
     - `rpc-url = "/transmission/"`
     - `rpc-host-whitelist-enabled = true`, `rpc-host-whitelist = <domain>`
     - `rpc-whitelist-enabled = true`, `rpc-whitelist = "127.0.0.1,::1"`
     - `rpc-authentication-required = false`. Put this comment next to it:
       access control is the tailnet grant plus Caddy's peer-address check, as for Suwayomi;
       add an rpc-password via credentialsFile if local processes on Apollo become untrusted.
   - `systemd.services.transmission.unitConfig.RequiresMountsFor = ["/srv/media" "/var/lib/transmission"]`
     (and the same for `transmission-setup` if it needs the mount).
   - Persist `/var/lib/transmission` with `mnemosyne.dirs` and list it plus
     `/srv/media/downloads/torrents` in `resources`.
   - Do NOT add extra hardening beyond the module's own; Apollo has AppArmor enabled and the
     module ships a profile. Make sure the AppArmor profile still permits the chosen paths
     (it derives them from settings; just confirm).

4. **Caddy virtual host** for the domain, same `tls { … }` block as Suwayomi, `logFormat = null`:

   ```
   route {
     ${common.denyOtherHTTPSClients cluster "transmission"}
     handle /transmission/rpc {
       reverse_proxy <dial rpc endpoint>
     }
     respond 404
   }
   ```

   Only the RPC path is reachable. The bundled web UI must not be exposed.
   Add an assertion like Suwayomi's (firewall on, Caddy not opened, DNS-01 enabled).

5. **Remove qBittorrent from the music service** (`system/services/music/default.nix`,
   `system/services/music/cluster.nix`):
   - remove `services.qbittorrent`, `qbitProfileDir`, `qbitConfig`, `qbitInitialConfig`, the
     `systemd.services.qbittorrent` override, the `/qbittorrent` redirect and `handle_path`
     in Caddy, the `qbittorrent` endpoint/endpointName, the `/var/lib/qBittorrent` resource and
     mnemosyne entry, and the `["services" "qbittorrent" "enable"]` activation entry.
   - tmpfiles: `/srv/media/downloads` becomes `root:media-downloads` mode `2770` (was owned by
     user `qbittorrent`). Remove the `/srv/media/downloads/lidarr` entry (qBittorrent's
     category dir; leave the directory on disk, tmpfiles does not delete it).
   - Delete `system/services/music/reconcile-qbittorrent-domain.py`,
     `nix/tests/music-domain.nix`, and its registration in `nix/tests/default.nix`.
   - grep the whole repo for `qbittorrent`/`qBittorrent`/`8080` leftovers (tests, fixtures,
     docs) and update them.

6. **Desktop client** (`system/profiles/desktop/default.nix`):
   - Add a small script package `torrents` that runs
     `exec transmission-remote https://<domain>:443/transmission/ "$@"` using
     `${pkgs.transmission_4}/bin/transmission-remote`. Use `pkgs.writeShellApplication`.
     Take the domain from `cluster.endpoints.transmission.https.domain` if the desktop profile
     can receive the `cluster` module argument (check how other desktop modules get it);
     otherwise hard-code `torrents.dysthesis.com` and report that.
   - Add a desktop entry (`pkgs.makeDesktopItem`, name e.g. `torrents-add`,
     `exec = "torrents -a %u"`, `mimeTypes = ["x-scheme-handler/magnet" "application/x-bittorrent"]`,
     `noDisplay = true`) and install both via `environment.systemPackages`.
   - Change the association `"x-scheme-handler/magnet" = ["transmission-gtk"]` to the new entry and add
     `"application/x-bittorrent"` to the same entry.
   - Remove any local `transmission-gtk` package from desktop profiles if one is installed.

7. **Docs**: add a "Torrents" section to `hosts/apollo/README.md`, in the existing style
   (short sentences, British spelling): apply the generated Headscale policy and DNS on
   Bifrost; usage `torrents -l`, `torrents -a <magnet>`; the peer port 51413 is open on
   Apollo's firewall but a router port forward to 10.0.20.86 is a manual, optional step for
   incoming peers; Lidarr can add Transmission as a download client at host `127.0.0.1`,
   port 9091, URL base `/transmission/`, directory under `/srv/media/downloads/torrents`.
   Also update the music section in the same file if it mentions qBittorrent.

#### Acceptance criteria / checks to run

- `nix eval .#nixosConfigurations.apollo.config.system.build.toplevel.drvPath` succeeds.
- Evaluate a desktop host's toplevel drvPath too (find a host with the desktop profile).
- Run the cluster checks and any tests that cover catalogue/access/endpoints
  (`nix/tests/cluster-checks.nix`, `cluster.nix`, `endpoint-dials.nix`, `desktop-checks.nix`, …).
  Find how checks are exposed in `flake.nix` (`checks = pkgs: …`) and build the relevant ones
  with `nix build .#checks.x86_64-linux.<name>`. Do not do a full `nix flake check` of all
  hosts if it is very expensive; build the checks that touch what you changed. If a check
  hard-codes the list of services/grants/endpoints, update it to include `transmission`.
- Evaluate and print the generated `/etc/transmission/settings.json` equivalent: show
  `config.services.transmission.settings` for apollo as JSON.
- Show the generated Caddyfile snippet for torrents.dysthesis.com.
- Formatting: run the repository formatter on changed Nix files (check Justfile / flake for
  alejandra or similar).

#### Report

List every file changed/created/deleted, each local implementation choice you made, the
exact check commands run with pass/fail, and anything you could not do.
