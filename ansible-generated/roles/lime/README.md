# lime

[lime](https://github.com/regulad/lime) unlocks FileVault-encrypted Macs that
restarted on their own, answering macOS's pre-boot SSH unlock with each Mac's
password. It finds Macs by mDNS through systemd-resolved and identifies each
by its pinned host keys. lime's own README covers how it works and the setup
on each Mac.

## What the role does

- **Installs lime's package** from Nexus's `lime-apt` repository, which lime's
  release workflow publishes to, adding the repository with its key. The host's
  automatic updates take each new release, and the package restarts a running
  lime. amd64's package is built for x86-64-v3, which the role checks, and
  either architecture's needs systemd 258 and the glibc of Ubuntu 26.04, or
  later.
- **Removes what earlier versions of the role installed** from GitHub's release
  archives, once the package is there.
- **The release reports to Sentry,** as lime's PRIVACY.md sets out: a
  session per start and a count of each password sent at the pre-boot
  unlock, nothing about the Macs.
- **Writes `/etc/lime/lime.toml`** from `lime_interfaces` and `lime_macs`, out
  of logs and diffs, as it names each Mac's unlock account, which hosts keep in
  SOPS.
- **Seals each Mac's password**, from `lime_passwords` in SOPS, as the
  credential `lime.<name>` in `/etc/credstore.encrypted`, encrypted
  `--with-key=host+tpm2`. A credential that is missing, holds another password
  or no longer decrypts, as after losing the vTPM, is encrypted again from
  SOPS. Credentials of Macs no longer listed are removed.
- **Runs lime** at boot.

## Not covered

- **The host's mDNS:** systemd-resolved must have mDNS on for each interface
  in `lime_interfaces`, which the host's own configuration sets.
- **Each Mac's side:** its hidden unlock account, and the sshd drop-in that
  leaves that account nowhere once the Mac is booted, by lime's README.
