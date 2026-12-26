# Apollo media services

## Books

Apply the Headscale policy and DNS records on Bifrost as well as Apollo's
configuration. Before first start, close desktop Calibre and back up the
whole library. Before the first live switch, create the persistent directories
on Apollo as root:

    mkdir -p -m 0700 /nix/persist/{srv/books,var/lib/{calibre-web-automated,shelfmark}}

With both book containers stopped and persistent storage mounted,
put a **copy** in `/srv/books/library` with `metadata.db` at its root.
Never merge two libraries or point desktop Calibre at the live copy.

1. Open https://books.dysthesis.com on an owner device. Change the default
   admin password immediately. In CWA Settings disable automatic conversion
   before ingestion so PDF textbooks stay intact. Check counts, tags,
   custom columns and multi-format titles against the original.
2. Drop only disposable copies in `/srv/books/ingest` as user `books`.
   CWA deletes processed inputs. Test one EPUB and one PDF and check both
   formats before importing more.
3. Create a local download-only user for KOReader. Add
   `https://books.dysthesis.com/opds` as its OPDS catalogue.

### Requests

Open https://books.dysthesis.com/shelfmark/ from an owner device. Kobo
must get HTTP 403 there. Test the Calibre library check in Settings against
an existing book. Shelfmark reads the library but writes only to ingest.

Use Open Library, DNB, Moly or Databáze knih for discovery. Search IRC,
Soulseek or Prowlarr for releases and AudiobookBay for audio. Prowlarr
and AudiobookBay use Transmission. Shelfmark reads both download trees
without clearing transfers. Restart podman-shelfmark after rotating either
API key. For LibGen, add a working mirror in Settings.

Pick EPUB first across sources, then PDF only
if no suitable EPUB exists. The format list filters results, not their
order. For textbooks check the ISBN and edition, even on an owned match.

Back up /srv/books/library and both application state directories with
both containers stopped. Persistence alone is not a backup.

### Audiobooks

Open https://books.dysthesis.com/audiobookshelf/ on an owner device.
Create the local administrator and a book library at /srv/books/audio.
Use the same server URL in the phone app with a local listener account.
Shelfmark organises audiobook downloads separately from Calibre ingestion.
For a live upgrade, create /nix/persist/var/lib/audiobookshelf first.

## Music

Use an owner device on the tailnet. Navidrome owns the root of
`https://music.dysthesis.com`. The `/request` bookmark opens stock Aurral
on the same hostname at port 8443. A separate HTTPS origin lets its assets,
API and service worker use root paths without intercepting Navidrome.
`/lidarr/` and `/slskd/` keep their native URL bases. `/tubifarry`
opens Lidarr's plugin page; Tubifarry has no separate listener.

## Before activation

Back up Lidarr's data directory before starting the nightly on existing data.
A Nix generation rollback alone does not undo a database upgrade. Apply the
cluster tailnet policy as well as the Apollo configuration for port 8443.
The old Soularr state is retained, but its timer must not run alongside Tubifarry.

## First run

1. In Lidarr, select the desired quality and metadata profiles and add
   `/srv/media/music` as the root folder. Enable tagging with MusicBrainz
   metadata so Aurral can identify completed imports.
2. Check **System → Plugins** for Tubifarry. The deployment supplies the plugin;
   update it through Nix, not the UI. Under **Settings → Indexers** and
   **Settings → Download Clients**, add Tubifarry's slskd provider. Use
   `http://127.0.0.1:5030/slskd` and Apollo's existing `slskd_api_key`.
   Test both entries. Lidarr and slskd share the download directory
   `/srv/media/downloads/soulseek`; no remote path mapping is needed.
3. Open `/request` and create a local Aurral administrator. Set its writable
   library inside `/data` and add `/library` as a **read-only folder**.
   The latter is Lidarr's library, also read by Navidrome.
4. In Aurral's **Settings → Plugins**, install the official **Lidarr** plugin.
   Use `http://127.0.0.1:8686/lidarr` and the API key from Lidarr's
   **Settings → General**. Select **Test**, enable the plugin, and put Lidarr
   first for album downloads. Leave Aurral Connect and managed slskd off.
   For single-track requests, [configure external slskd](#aurral-track-source);
   the Lidarr plugin only handles albums.
5. Request one album. Verify its progress in Lidarr and slskd, the import
   under `/srv/media/music`, and playback in Navidrome after a library scan.
   From outside the tailnet, neither HTTPS port should be reachable.

## Torrents

Apply the generated Headscale policy and DNS records on Bifrost as well as
Apollo's configuration. From an owner desktop on the tailnet, use
`torrents -l` to list torrents and `torrents -a <magnet>` to add one.
Opening a magnet link or a `.torrent` file also adds it to Apollo.
`https://torrents.dysthesis.com` serves only RPC, not a web interface.

Apollo's firewall opens TCP and UDP port 51413. Forward that port to
`10.0.20.86` on the router if you want incoming peers. This step is manual
and optional.

In Lidarr, add Transmission under **Settings → Download Clients**. Use host
`127.0.0.1`, port `9091` and URL base `/transmission/`, without SSL. If you
set a download directory in Lidarr, use one under `/srv/media/downloads/torrents`.
No remote path mapping is needed.

## Recover stalled music requests

1. Use the Aurral library and Lidarr's monitored release to check what is
   missing. Aurral's job history and Lidarr's queue can still report failure
   after a later import. Group album jobs by release group, not by track.
   A request without a MusicBrainz ID needs a separate identity check.
2. Check Lidarr's health, download client, and progress before retrying.
   A Soulseek peer can show a free slot but leave a transfer queued remotely.
   If only a few files are missing, look for those files from another peer
   before downloading the whole album again.
3. For a partial download, use Lidarr's manual import in copy mode only for
   missing tracks. Check the recording, position, duration and audio format
   against the monitored release. Do not replace existing files, switch the
   release, or relax the global match threshold to clear a queue warning.
   Verify the library files and that Aurral can see them under `/library`.
4. For torrents, test Transmission in Lidarr after a switch. Keep the old
   qBittorrent client disabled. A local RPC response of HTTP 409 for a
   request without a session header confirms the listener is up, not that a
   torrent can download. If the daemon reports another process is using its
   configuration directory, check the kernel journal for AppArmor
   `file_lock` denials before touching the lock file.

Lidarr's current **Lossless preferred** profile permits high-quality lossy
files and upgrades to the lossless group. The group does not rank FLAC
24-bit above FLAC. Do not replace files based on bit depth alone. The Aurral
Lidarr plugin only takes album requests. Retrying a single-track request
without a separate track source will not start a search.

### Aurral track source

In Aurral's download settings, add **external slskd** at
`http://127.0.0.1:5030/slskd` with Apollo's existing slskd API key.
Map slskd's `/srv/media/downloads/soulseek` to `/soulseek`. Set the
slskd album priority after Lidarr so that Lidarr still handles albums
first. Test one missing single-track request before retrying a batch.

The container has read-only access to the download folder. Aurral copies
files into its writable library; it cannot remove the source files.
Check that new transfers are readable before giving access to old files.

### Live recovery watch

During the current recovery, Apollo checks for missing Billie Eilish tracks
and retries up to eight single-track requests at a time. The retry and
import units expire after four hours. Follow their output on Apollo:

```sh
journalctl -fu apollo-aurral-backlog -u apollo-billie-import
```

On the owner desktop, `apollo-music-watch.service` samples Apollo once
per minute. It sends desktop notifications for new errors, 30 minutes
without progress, and the end of the recovery window. It does not change
the queue. Check its journal with
`journalctl --user -u apollo-music-watch -e`. These units are transient;
they do not restart after reboot or wake an assistant session.

For persistent monitoring, report three separate states: transfer stalled,
download complete but import failed, and request still missing from the
library. Use recording or release-group IDs and check for existing files
before retrying. An old error in the queue is not proof of a missing file.

After a slskd restart, check both the current transfer state and the
library before retrying. A batch enqueue can return HTTP 429 while some
or all files enter the queue. Read back each requested file's state
before sending another enqueue. Do not retry a transfer that is active
or a request that already has the correct file.

Before searching for a quality upgrade, inspect all files indexed for
the requested recording, including read-only sources. The file in an
old job record may not be the best copy in the library. For a same-title
match with a different recording ID, check the release, ISRC and duration.
A title and duration match alone is not enough. Leave a rejected match
out of the library and search for the requested recording instead of
relaxing the match threshold.

## Manga on Suwayomi

Use `https://manga.dysthesis.com` from an owner device or a node with the
`reader` role, such as `kobo`. The reader role does not grant music access.
Manga and music share port 443, so Caddy checks the tailnet peer address
for each site. Suwayomi listens on loopback and uses tailnet access control
instead of a separate application login.

### Before activation

Apply the generated Headscale policy and DNS records on Bifrost as well as
the Apollo configuration. Before a first live switch, create the two
bind-mount source directories on Apollo as root:

```sh
mkdir -p -m 0700 /nix/persist/srv/manga /nix/persist/var/lib/suwayomi-server
```

Check free space on Apollo. Chapter CBZ files go
in `/srv/manga`; library and read state go in `/var/lib/suwayomi-server`.
Persist and back up both paths. The app's scheduled database backups do not
back up the chapter files.

### First read

1. Open the URL on the phone. The Keiyoushi protobuf store is configured
   by Nix. In **Browse → Extensions**, install the sources you use.
   To move a Mihon library, restore its `.tachibk` file after installing
   the matching sources. The backup does not contain chapter files.
   Add one paged manga and one vertical-scroll manhwa to the library.
   Queue a few chapters manually. Automatic chapter downloads start off.
2. In KOReader, connect [koreader-tailscale] to
   `https://headscale.dysthesis.com` with the existing Kobo identity.
   Do not register a second peer if the Kobo is already enrolled.
   Test in kernel TUN mode first. The Suwayomi plugin uses LuaSec for HTTPS,
   and upstream LuaSec rejects KOReader's HTTP proxy. Do not assume
   userspace mode can reach this HTTPS endpoint.
3. In the [Suwayomi plugin], enter the manga URL. Leave the method on
   Basic Auth with empty credentials and test the connection. Download a chapter from the
   phone's hotspot, then finish it offline. Reconnect, sync, and check
   the phone's read state. Test mid-chapter handoff separately; chapter
   read-state sync does not guarantee it.
4. From a peer with no manga grant, confirm that the manga site is unreachable.
   From the Kobo, confirm that the music site returns HTTP 403 and
   that port 8443 is unreachable.
   If the device has network access but the Suwayomi plugin fails, try
   the OPDS catalogue at `https://manga.dysthesis.com/api/opds/v1.2`.
   Treat OPDS as a download fallback, not read-state sync. If neither
   client can connect, copy CBZ files to the Kobo by USB for offline reading.

[koreader-tailscale]: https://github.com/victoria-riley-barnett/koreader-tailscale
[Suwayomi plugin]: https://github.com/LK4D4/suwayomi.koplugin
