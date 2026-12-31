# aboriginal

VM 100 on gonkputer: a hardware install of Ubuntu imaged into a VM, managed by
this repository alone; regulad/dotfiles, which kept it as a remote workstation,
no longer applies here. In regulad's home, only the Syncthing hub's folders
are managed, by `syncthing_hub`, and regulad's own jobs below are set up by
hand. Its services
are a few native units and containers, moved off Docker onto Podman, as
Parker decided, although AGENTS.md otherwise keeps a host on its runtime. mosquitto and ring-mqtt are Quadlets (`services.yml`). The compose
projects become podman-compose stacks in `/opt/<name>`, each run by
`podman-compose@<name>.service`: jellyfin, homeassistant and nextcloud.
What ties a service to this VM is the hardware passed through to it or the
mounts of the restic `nas` archive. Services with neither move to containers
of their own.

The VM passes through three PCI devices: the RX 6800, the AX200's Wi-Fi and a
USB card (a Renesas uPD720201). Its only USB passthrough is the AX200's
Bluetooth, which is wired to the motherboard; every other USB device it uses
plugs into the card: TubesZB's Zigbee stick, a second Bluetooth adapter and the
UPSes.

## Staying

- **jellyfin and llama-server**: the passed-through RX 6800 (`renderD129`),
  Jellyfin for VA-API transcoding and llama-server through ROCm.
  - Jellyfin's image follows `jellyfin_major` (12), which only
    `maintenance.yml`'s `jellyfin-upgrade` moves, with a copy to roll back to
    and its plugins rebuilt for the new release.
    Its LDAP plugin reads its CA from `LdapRootCaPath`, to which `ca_trust`'s
    HOME.ARPA anchor is bound while it binds to the freeipa stand-in.
  - llama-server's unit and its API key, in SOPS, are host files. The
    llama.cpp it runs is built on this host, in `/opt/llama.cpp`, by
    `maintenance.yml`'s `llama-cpp-build`, at the commit `llama_cpp_commit`
    declares on regulad/llama.cpp's `aboriginal` branch: upstream with one
    change to `ggml/src/ggml-cuda/fattn-common.cuh`, which lets a launch go
    ahead with one block where HIP's occupancy API reports none on RDNA2
    (ggml-org/llama.cpp#23310). Each build has a directory of its own, and
    `build`, from which the unit runs, points at the current one. It listens
    on IPv4 and IPv6, a socket for each.
  - Its model, `llama_server_model`, is on CephFS in
    `/mnt/cephfs/application/llama-models`. Where either of its files is
    missing, the unit downloads both from Hugging Face before it starts, with
    the `hf` of a global pipx install; the repository is public, so it needs
    no token.
  - The self-built server stays, by Parker's choice, over llama.cpp's own
    `server-rocm` image. Upstream keeps the assert the change removes, and a
    diagnosis in ggml-org/llama.cpp#27674 blames distribution builds of ROCm
    7.1's `comgr`, such as the Ubuntu 7.1.1 this host links against, which
    report too few registers on gfx10. The image, built on AMD's ROCm 7.2.1,
    may not need the change, but it is rebuilt daily and not tested on GPUs.
- **nextcloud and Samba**: the `nas` archive's overlays,
  `/mnt/media` and `/mnt/nextcloud`, with their upper layers on CephFS.
  - Samba's whole `smb.conf` is a host file; its one passdb user, regulad, is
    Samba's own state. smbd requires the mounts, which wait for restic:
    `mnt-restic.service` has no start timeout, so at a cold boot of the whole
    cluster, when B2 is out of reach until arawi's DHCP answers, the units that
    need the mounts wait for them instead of failing. nmbd, which timed out at
    such a boot before aboriginal had its IPv4 lease, retries until it starts.
  - Nextcloud, its MariaDB and its Redis are a podman-compose stack on a
    network of their own, published on IPv4 alone for ingress's Caddy, the
    family its `trusted_proxies` name. Its image is the stock one, with the
    host's `/etc/ssl/certs` bound in for its LDAPS to wako; its code is the
    `nextcloud_html` volume, which the image's entrypoint upgrades, and its
    data `/srv/nextcloud`, its own state, as is its database volume. All of
    them are no-COW, the volumes as Podman's storage now is. It follows
    `nextcloud_release`, a major, which only `maintenance.yml`'s
    `nextcloud-upgrade` moves, one major at a time, with a copy to roll back
    to, and only once every enabled app has a release for the next; its
    background jobs run from `nextcloud-cron.timer`. Its URLs leave out
    `index.php`: its `.htaccess` has `occ maintenance:update:htaccess`'s
    section, and `config.php`'s `htaccess.IgnoreFrontController` makes links
    made on the command line, by its background jobs and `occ`, leave it out
    too, as News's page needs.
  - Its configuration is the `nextcloud` role's, from `nextcloud.yml`:
    `config.php`, whole, alone in its config volume; its apps; their settings,
    its LDAP configuration on wako among them; and Mail's provisioning.
    `nextcloud-app-update.timer` updates its apps daily to their newest
    releases for its major, at the start of its maintenance window.
  - Mail gives each LDAP user an account on mail, logging in as
    `<uid>@regulad.xyz` with their own Nextcloud password, which is their
    directory's. regulad, a local user of Nextcloud's own, keeps the account
    he added by hand.
  - News Mail, our own app from
    [`regulad/news_mail`](https://github.com/regulad/news_mail), a submodule
    in this host's `files/` under the `nextcloud_apps` volume, mails each News
    user, from Nextcloud's own
    address, their unread entries, one mail per feed, and then marks them
    read in News; so each feed update's new entries go out once, at the next
    cron run after News fetches them. Every News user with an address gets
    them; there is no setting.
- **NUT**: the UPSes on USB; Home Assistant's `nut` integration reads upsd.
  upsd runs alone: nothing is to act on a power cut for now, so upsmon is
  masked, as `nut.target` would start it to fail. `ups.conf` names the two
  UPSes, `cyberpower` and `cp1500`, both CyberPower's, which `usbhid-ups`
  tells apart by their USB product IDs. Its configuration is host files; NUT
  keeps hass's password in plain text in `upsd.users`, so it is in SOPS.
- **lime**, which unlocks overture's FileVault at its pre-boot SSH unlock:
  the `lime` role installs its package from Nexus's `lime-apt` and runs it at
  boot, and the automatic updates upgrade it. Its credential
  is sealed to the VM's vTPM (`tpmstate0` on `local-lvm`), which
  `vm-aboriginal.tf` declares with its changes ignored, as applying it would
  replace the TPM with an empty one. The password itself is in
  `secrets.sops.yml` (`lime_passwords`), and the role seals it again wherever
  the credential no longer decrypts.
- **homeassistant, matter-server, mosquitto and ring-mqtt.** They would suit a
  Home Assistant OS VM with the USB devices passed through, but Home Assistant
  needs the host's Bluetooth stack: its Bluetooth integrations reach BlueZ
  over `/run/dbus`. ZHA holds the Zigbee stick on `/dev/ttyUSB0`.
  - Home Assistant and matter-server are a podman-compose stack, privileged,
    on the host's network. Home Assistant's config directory, on the SSD, is
    its own state. Its image follows `homeassistant_release`, a monthly
    `YYYY.MM` release, which only `maintenance.yml`'s `homeassistant-upgrade`
    moves, with a copy to roll back to. It writes its own root, installing
    its integrations' Python packages into the image as it loads them, so a
    new container installs them again at its first start. A stop gives it
    the 4 minutes its image's s6 allows, where Podman's default is 10 s.
  - It is `hass-livingston.regulad.xyz` through ingress's Caddy, over IPv4
    alone, as Jellyfin is: its HTTP settings, in `.storage/http` since
    2026.10 rather than `configuration.yaml`, trust `X-Forwarded-For`
    from ingress's reserved IPv4 address only, as ingress's GUA rotates,
    and ban a client after 5 failed logins, which any request to its API
    without a valid token counts as.
  - matter-server is matterjs-server, which migrated python-matter-server's
    fabric at its first start, in the stack's `matter_data` volume;
    `maintenance.yml`'s `matter-server-migration-cleanup` removes what the
    Python server leaves there. It uses no Bluetooth, listens on loopback
    only, and has `NET_RAW`, which its ping needs.
  - mosquitto and ring-mqtt share the host's network, as Home Assistant does,
    which reaches mosquitto on localhost. Their configuration is host files,
    and ring-mqtt's Ring refresh token is state in its volume. Podman's
    auto-update replaces the watchtower ring-mqtt had of its own.

## regulad's own jobs

Set up by hand in regulad's account and not managed here; what they run is
declared here, system-wide.

- **bandcampsync**, a rootless Quadlet (see Moved).
- **dce-backup**, a user timer running DiscordChatExporter's incremental
  backup through regulad's rootless Podman, with `podman-docker`'s `docker`,
  which its `backup.py` requires; and `dcef`, which `archive` serves (see
  Removed). Its clone in `~/dce` is the `aboriginal` branch of
  [`regulad/DiscordChatExporter-incrementalBackup`](https://github.com/regulad/DiscordChatExporter-incrementalBackup):
  upstream with a pids limit of 8192 for the container, and the bind mounts'
  sources made before `docker run`, as Podman, unlike Docker, refuses a
  missing one.
- **github2forgejo**, from regulad's crontab, every six hours: mirrors regulad's GitHub repositories to Forgejo, with Nushell's `nu`
  from upstream's release (`host_files_archives`).
- **The YouTube Music and Videos downloads**, from regulad's crontab, daily,
  into `/mnt/media`, with pipx's `yt-dlp` and Node.js for YouTube's
  JavaScript challenges (`/etc/yt-dlp.conf`). Their cookies are in
  `~/.local/state/yt-dlp`, a folder of the Syncthing mesh.
- **mangadex-download@**, user timers, one per title, with pipx's
  `mangadex-dl`.

## Moved

- **rsshub**: to the `rsshub` container, a Quadlet behind Caddy on ingress,
  in place of aboriginal's Cloudflare tunnel.
  - Stateless. The four routes it serves all declare `requirePuppeteer: false`,
    and browserless served no session in a week, so the browserless container
    was dropped.
  - RSSHub's in-memory cache, its default, replaced Redis, which held 33 keys.
- **jenkins**: to the `jenkins` container, a Quadlet behind Caddy on ingress,
  in place of NPMplus and the tunnel, with `jenkins_home` on its own mount
  point. The stock image reads the container's Java keystore, which
  `ca_trust_java` keeps, in place of the `jenkins-ca` build.
  - It has no executors. Its Docker cloud `tinker` and its one agent, a
    phone, were unreachable and are removed, with aboriginal's `jenkins`
    user, which only carried the tunnel to `tinker`.
- **I2P**: the `i2p` container runs i2pd, whose SAM qb uses. The old I2P's
  volumes and its tunnel route are removed.
- **qb-clearnet**: to the `qb` container, the lab's one qBittorrent, a Quadlet
  saving into `/mnt/cephfs/homes/regulad/downloads`, renamed from
  `downloads-clearnet`, with its settings seeded from qb-clearnet's and its web
  UI on the tailnet through Tailscale Serve.
- **docker-nexus**: to the `nexus` container, a read-only Quadlet of
  `sonatype/nexus3`, since moved from OrientDB to H2, behind Caddy on ingress,
  with its data on its own mount point. `cr.regulad.xyz` is a virtual host on Nexus's one port
  in place of a connector of its own. Compacting its blob store first gave
  back 35 G of abandoned Docker uploads, and its dead LDAP realm is gone.
  aboriginal's root went from 93 % to 62 % full.
- **bandcampsync**: to regulad, a rootless Quadlet of his own in
  `~/.config/containers/systemd`, set up by hand and not managed here, as its
  Bandcamp session cookies are volatile and renewed by hand. It still saves
  into `/mnt/media/Bandcamp`.

## Removed

- **llama-rpc**: disabled, and its cache directory empty. Its master,
  the dormant `llamarpcmaster` container, is destroyed too.
- **NFS**: the server exported only Jellyfin's config and cache, to two
  rffmpeg transcode hosts, and the stock Jellyfin image it runs has no
  rffmpeg. Nothing mounted NFS, so `nfs-common` and `rpcbind` went with it,
  and so did rffmpeg's configuration, key and mounts.
- **vsftpd**: cleartext FTP for local users, on no other host. Its logs, kept
  since it was installed on 2026-02-24, showed logins only on that day, and
  after that only refused anonymous logins, the last on 2026-07-21.
- **The tor snap**: it served nothing; qb-tor ran its own tor.
- **qb-tor**, with its tor sidecar, its route, its DNS record and its
  downloads, kept only for seeding; what was wanted had been copied out.
  Nothing else used tor, so no tor container replaces it. The Tor Project
  calls BitTorrent over Tor unsafe, as clients leak their address outside the
  proxy, and a burden on its exits.
- **The stopped compose projects**: mollysocket, monero, timebomb and
  visualstudiocode, with their volumes. monero's held no wallet.
- **The orphaned Docker volumes**, of projects long gone or moved.
- **Leftovers**: wings, bees (built from source and never run, with no hash
  table), MariaDB's data and user, and libvirt's configuration. ollama was
  already gone.
- **The HOME.ARPA FreeIPA client**: its packages, the SSSD suite and what
  only they needed, with their PAM profile, NSS entries, Kerberos and LDAP
  client configuration, and state. The HOME.ARPA CA stays trusted, from
  `ca_trust`.
- **winbind**: a standalone Samba does not use it.
- **monitor_docker**: a custom component of Home Assistant's, reading Docker's
  socket for two containers that no longer existed.
- **Old tooling in root's home**: a B2 pruning script with an account file
  holding no key, the mail null-client script, an old backup run's output, a
  GPT backup of the original, larger disk, the IPA client's directory, and
  the `nextcloud-ca` build context.
- **cloudflared**, with the tunnel and its last routes' DNS records:
  `hass-livingston`, since back on ingress's Caddy, `archive` and
  `qb-clearnet`.
- **Docker's nextcloud project**: `/root/compose/nextcloud`, its containers,
  volumes and network, the `nextcloud-ca` image, root's cron line for its
  background jobs, and root's hourly Docker prune jobs.
- **Docker**: its packages (`docker.io`, `docker-buildx`,
  `docker-compose-v2`, `containerd`), state, configuration, `docker.service`
  override, bridge, and firewalld zone and policy. `runc` stays, as Podman
  runs on it.
- **nginxproxymanagerlocal**: NPMplus, its MariaDB and its ldap-auth. Every
  proxy host was reached only through the tunnel; the one still wanted,
  `archive` (regulad's rootless `dcef`), is now Caddy's on ingress, behind an
  ldap-auth of ingress's own, bound to wako as `svc-ingress`. Its bind
  account on the freeipa stand-in, `svc-nginxproxymanager`, is deleted.
