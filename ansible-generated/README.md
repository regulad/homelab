# Ansible: generated hosts

The Proxmox guests and OCI
instances that OpenTofu creates or adopts. This stage runs after OpenTofu and
reads **only** OpenTofu state, through the `cloud.terraform.terraform_state`
inventory plugin; it never sees the hand-written hardware inventory. Hardware hosts are
configured from [`ansible-hardware/`](../ansible-hardware/README.md).

| Path | Contents |
|---|---|
| `inventory/<root>.terraform_state.yml` | One inventory source per OpenTofu root; every host joins the `generated` group |
| `bin/tofu-<root>` | The `tofu` each source runs, with that root's state encryption settings |
| `inventory/group_vars/`, `inventory/host_vars/<host>/` | Variables, including each host's `services.yml` |
| `playbooks/site.yml`, `playbooks/maintenance.yml` | The stage's playbooks: each imports `ansible-common/playbooks/`'s of the same name, the plays both stages share, then adds its own |
| `roles/` | Roles only this stage uses |
| `requirements.yml` | Collections, pinned to exact versions as roles first need them |

| Role | Purpose | Hosts |
|---|---|---|
| `base` (shared) | Packages, admin user, timezone, and sshd hardening only where it is already policy | `generated` |
| `tailscale` (shared) | Tailscale client; joins only when `tailscale_join` is set | `generated` |
| `podman` | Installs Podman; `playbooks/maintenance.yml --tags podman-volatile` moves aside its volatile stores when an unclean stop left them unreadable, and starts the Quadlets that failed | `podman_hosts` |
| `firewalld` (shared) | firewalld and the zones a host declares, with `tailscale0` trusted | own-kernel Linux hosts |
| `host_files` | Native files, templates, links, release downloads and archives, system users, packages installed or removed (APT, or dnf on Enterprise Linux), files and native units removed, pinned pipx applications and virtual environments, SELinux booleans, file-context rules (with `restorecon` below each) and mode, and systemd units from `host_vars` and `files/<host>/`; secret content from SOPS; files shared by several hosts from `files/shared/`; optional validation before a file is replaced, and reload instead of restart | generated hosts except `arawi` |
| `certbot` | Let's Encrypt certificates through certbot's Cloudflare DNS-01 plugin: issues each listed certificate certbot lacks, keeps its challenge settings and whether renewal reuses its key (`reuse_key`), and leaves renewal to the package's timer (`certbot_timer`: `certbot.timer`, or EPEL's `certbot-renew.timer` on Enterprise Linux) | `certbot` |
| `docker` | The distribution's Docker enabled at boot, with `daemon.json` from `docker_ula_prefix` (IPv6 on the default bridge) and `docker_daemon_settings`, rewritten only when its parsed settings differ, and root logged into each of `docker_registries` through `community.docker.docker_login`; its `compose` entry point, after `host_files`, brings up each of `docker_compose_projects` through `community.docker.docker_compose_v2`, pulling only missing images | `docker_hosts` |
| `wings` | Pterodactyl Wings at a pinned, checksummed release by its documented installation, on the `docker` role's Docker; never writes the panel's `config.yml`; `playbooks/maintenance.yml` upgrades it to `wings_version` | `wings` |
| `watchdog` | The watchdog daemon pinging the VM's virtual watchdog device, with the package's debconf answers kept in step so upgrades keep the module | `watchdog`, the VMs whose watchdog device OpenTofu enables |
| `resolved` | systemd-resolved resolving mDNS and answering it for the host's name on its links (`resolved_networks`), with `MulticastDNS=no` where the `avahi` role reflects it; in Proxmox containers, resolved's stub as `/etc/resolv.conf`, which Proxmox is told to leave alone, with arawi's IPv6 and IPv4 addresses and domain as each link's DNS and router advertisements' DNS servers left out | `ubuntu:!oci`, where `resolved_enabled` |
| `quadlet` | Quadlet units rendered from each host's `quadlet_services`, and `.network` units from its `quadlet_networks` | `podman_hosts` |
| `freeipa_server` | A FreeIPA server, installed once by `ipa-server-install` with its own CA, no integrated DNS and no NTP client; the Directory Manager's, Dogtag's administrator's, admin's and `freeipa_server_user_passwords`' passwords set wherever they do not bind, as the Directory Manager through LDAPI, with expirations out of reach; its directory answers anonymous clients only with the root DSE, migration mode is off, and the sudo options `freeipa_server_sudorule_options_absent` names are kept out of their rules through `ipasudorule` as admin (the `Admins` rule's `!authenticate`) | `freeipa_servers` |
| `freeipa_users` | FreeIPA's declared accounts, through the official collection's `ipauser` as `svc-ansible` on the server itself: `freeipa_users_public` merged by name with `freeipa_users_private`, of the same form, from SOPS, each account's addresses its whole list, and a password set only on creation | `freeipa_servers`, those whose host_vars list accounts |
| `ldap_proxy` | An OpenLDAP proxy (`ldap` backend and `rwm` overlay) rewriting one suffix into another's, presenting a given certificate, with the remote's schema, read as root on the remote, generated into it so filters on its attributes work | `ldap_proxies` |
| `freeradius` | FreeRADIUS in a site of its own, checking each password by binding to an LDAP directory as the user; clients and secrets from SOPS | `freeradius_servers` |
| [`softether`](roles/softether/README.md) | SoftEther VPN Server's Stable edition (4.x, not 5.x, whose Windows builds are unsigned and flagged by Defender), built from upstream's source tarball pinned by SHA-256, run from `/usr/local/vpnserver` under systemd once its `vpn_server.config`, state moved by hand, is in place | `softether_servers` |
| `pterodactyl` | Installs the Pterodactyl panel where none exists and keeps its `.env`; `playbooks/maintenance.yml` upgrades it to `pterodactyl_version` | `pterodactyl` |
| `nexus_repositories` | Nexus's repositories from `nexus_repositories_managed`, through its REST API as `svc-ansible`: each created where missing, and written whole where what Nexus returns differs from it with the listed settings, signing key and upstream login merged in; and the files of its raw repositories from `nexus_repositories_raw_files`, each uploaded where Nexus's copy differs. Its other repositories are left as they are; `playbooks/maintenance.yml` resends the proxies' logins, which Nexus never returns | `nexus_servers` |
| [`pbs`](roles/pbs/README.md) | Proxmox Backup Server from Proxmox's `pbs-no-subscription` repository: its S3 endpoint and datastore in B2 (`tofu/backblaze`'s `pbs` output) behind a cache on a disk of its own, the login a Proxmox VE cluster backs up with and its role on the datastore, and the datastore's garbage collection and verify job | `pbs_servers` |
| `nexus_security` | Nexus's own roles and users from `nexus_security_roles` and `nexus_security_users`, through its REST API as `svc-ansible`: each created where missing, updated where it differs, and its password set where Nexus rejects it; Nexus's other roles and users are left as they are. Also the capabilities of each type `nexus_security_capabilities` lists (through ExtDirect, the web UI's API), the active realms in `nexus_security_realms`' order, and the anonymous access settings in `nexus_security_anonymous` | `nexus_servers` |

Shared roles live in [`ansible-common/roles/`](../ansible-common/README.md),
which `ansible.cfg` lists after `roles/`.
`site.yml` is the stage's only playbook: every play converges hosts to the
declared state and is safe to rerun, and deliberate operations such as rolling
reboots or release upgrades are not playbooks. Package updates come from each
host's own automatic updater (unattended-upgrades, dnf-automatic).

## Inventory

Each `inventory/<root>.terraform_state.yml` reads one root's state. The plugin
runs `tofu init` and `tofu state pull` in a scratch directory holding only a
bare `backend "s3" {}`, so:

- each source file mirrors its root's backend settings, and the credentials come
  from the environment that sourcing a root's `prepare.sh` exports;
- the scratch directory has no `encryption` block, so `binary_path` names the
  wrapper `tofu-<root>` from `bin/`. That wrapper sets `TF_ENCRYPTION` for its
  own process from the root's decrypted inputs, keeping one root's encryption
  settings away from the others. Its names must match the root's `encryption`
  block.
- the plugin runs `binary_path` from the scratch directory, so it is a bare name
  found on `PATH`. Sourcing either root's `prepare.sh` puts `bin/` on `PATH`.
- each wrapper reads its root's decrypted inputs, so source both roots'
  `prepare.sh` once before the first run.

Every attribute of a mapped resource becomes a host variable, so
`ansible-inventory --vars` shows instance metadata such as SSH keys.

| Source | Hosts | `ansible_host` |
|---|---|---|
| `oracle.terraform_state.yml` | Each `oci_core_instance`, named by display name; an OS group from its `os` freeform tag | `<hostname label>.pubsub.wahlecloud.oraclevcn.com`; legacy `web` uses its public name, `doppelgangerhq.com` |
| `gonkputer.terraform_state.yml` | Each `ansible_host` in `tofu/gonkputer`: the requested guests Ansible manages (containers, and the VMs that can't use cloud-init), named by DNS name; groups `gonkputer`, `proxmox_vms` or `proxmox_containers`, and an OS group | VMs: the host name, `<name>.regulad.internal`. Containers: their VMID, which Mitogen's `lxc` connection enters on their node, `proxmox_node` (`inventory/group_vars/proxmox_containers.yml`). Nodes, in `proxmox_nodes` only: their SSH address, the hop to their containers |
| `nexus.yml` | None: a link to `ansible-common/inventory/nexus.yml`, Nexus's address and signing keys, which both stages share | |

All three load as one inventory, and `site.yml` runs once over the union.

## Running

Ansible reads `ansible.cfg` from the current directory, so run from this one,
after installing the pinned collections into the gitignored `collections/`:

```bash
. tofu/oracle/prepare.sh
. tofu/gonkputer/prepare.sh
go tool task ansible-generated:init             # installs the collections (an install: ask first)
go tool task ansible-generated:syntax
go tool task ansible-generated:check LIMIT=<host> -- --diff
cd ansible-generated && ansible-inventory --graph && ansible-lint --offline
```

A source that cannot be read fails the whole inventory, because `ansible.cfg`
sets `any_unparsed_is_failed`.

Both sources cache what they select from state for an hour, in
`~/.cache/regulad/homelab/terraform_state`, so a load skips `tofu init` and
`tofu state pull`. Every `<root>:apply` of the pipeline clears it; after an
apply made some other way, run the next command with `--flush-cache`. The
cache holds the hosts' variables in plaintext, values the state marks sensitive
included, so it stays outside the repository, under a home directory only its
owner can read.
