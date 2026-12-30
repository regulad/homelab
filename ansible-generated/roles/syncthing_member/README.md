# syncthing_member

A node of regulad's Syncthing mesh that dotfiles does not set up, such as a
server. It joins the mesh the way every workstation does: the hub, aboriginal
(`syncthing_hub`), is its introducer, and it offers the hub the folders it
lists. The hub's joining service accepts it by its tailnet tag, the tag rule of
[`syncthing_hub`](../syncthing_hub/README.md), and shares the folders back.

## What it does

- **Syncthing** is the `syncthing` package's system unit, `syncthing@<user>`,
  run by `syncthing_member_user`, whose UID is fixed (`syncthing_member_uid`)
  so that the folders' files belong to whatever reads and writes them. A
  different user holding that UID fails the run.
- **API key:** `/etc/syncthing-member/api-key.env` sets `STGUIAPIKEY`, from the
  host's `secrets.sops.yml`; the REST API listens on loopback alone.
- **The hub and the folders:** `syncthing-member-apply`, adapted from dotfiles'
  `syncthing-apply.py`, makes the hub the node's introducer at its tailnet
  address and shares each folder in `syncthing_member_folders` with it. It adds
  and updates, and never removes. The hub's device ID is in `secrets.sops.yml`,
  as dotfiles keeps it encrypted: the SHA-256 of the hub's certificate.
- **Folders:** each has the `id` and `label` dotfiles gives it everywhere, at an
  absolute `path` made for the user, with its `.stignore` written before
  Syncthing has the folder.
- **The run ends** when Syncthing reports the hub connected, for up to five
  minutes, and fails with what to look at otherwise.

## What it needs

The host carries the hub's tag, which the policy in `tofu/tailscale` lets reach
the hub on port 22000 and nothing else: `syncthing` in the host's
`tailscale_tags`.

## What it leaves alone

Devices and folders added in the GUI, and every other setting in `config.xml`.
