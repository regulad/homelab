# Ansible: hardware hosts

The machines OpenTofu cannot
create, such as the Proxmox nodes. This stage runs after `tofu/backblaze` and before the
other OpenTofu roots. Its inventory is **only** the hand-written `inventory/hardware.yml`;
the one OpenTofu output it reads is `tofu/backblaze`'s `restic`, the restic role's
repository and keys. Generated hosts are configured from
[`ansible-generated/`](../ansible-generated/README.md).

| Path | Contents |
|---|---|
| `inventory/hardware.yml` | Hardware hosts by tailnet MagicDNS name, under the `hardware` group; network switches by SSH host, under the `switches` group |
| `inventory/nexus.yml` | Nexus's address and signing keys, a link to `ansible-common/inventory/nexus.yml`, which both stages share |
| `files/<switch>/running-config`, `running-config.j2` | A network switch's whole running configuration; the SG300s' as templates taking their password hashes from SOPS |
| `files/<node>/` | Byte copies a role places on a Proxmox node, at their paths there: its `/etc/network/interfaces` |
| `bin/with-switch-keys` | Runs a command with each SG300's `svc-ansible` key in a throwaway ssh-agent and OpenSSL's security level lowered (`openssl-legacy.cnf`) |
| `plugins/` | The SG300s' cliconf (community.ciscosmb's, typing each command with one end of line, and working out and sending configuration changes), terminal and filter plugins |
| `inventory/group_vars/`, `inventory/host_vars/<host>/` | Variables |
| `playbooks/site.yml`, `playbooks/maintenance.yml` | The stage's playbooks: each imports `ansible-common/playbooks/`'s of the same name, the plays both stages share, then adds its own |
| `roles/` | Roles only this stage uses |
| `requirements.yml` | Collections, pinned to exact versions as roles first need them |

| Role | Purpose | Hosts |
|---|---|---|
| `base` (shared) | Packages, admin user, timezone, and sshd hardening only where it is already policy | `hardware` |
| `tailscale` (shared) | Tailscale client; joins only when `tailscale_join` is set | `hardware` |
| `proxmox_cluster` | Proxmox and Ceph cluster settings that `bpg/proxmox` cannot manage | `proxmox_nodes` |
| `ifupdown2` | A Proxmox node's network: `dhclient` kept from DHCPv6 by ansible-common's `dhclient` role, a dependency; and the node's whole `/etc/network/interfaces`, byte for byte from `files/<node>/`, read by ifupdown2's parser before it replaces the live one and loaded with `ifreload` when it changed | `proxmox_nodes` |
| `networkmanager` | A host's whole network through NetworkManager, its desktop's own: each declared profile through `community.general.nmcli`, with `nmcli connection modify` for properties the module has no option for, reapplied to its device when it changed; every other profile NetworkManager keeps on disk deleted; the files in `/etc/netplan` other than NetworkManager's own and Ubuntu's removed; and its `conf.d` drop-ins | `networkmanager` |
| `resolvconf` | A host's resolvers from the network: resolvconf writes `resolv.conf` from the DHCP lease's, through dhclient, and the ones router advertisements carry, through rdnssd, those with a ULA first | `proxmox_nodes` |
| `ceph_rgw` | The Ceph RADOS Gateway: each instance's `ceph.conf` section and unit, its options in Ceph's configuration database, its users with their S3 keys from the shared `rgw_keys`, and its buckets with their canned ACLs and policies, through its own `rgw_user` and `rgw_bucket` modules (`radosgw-admin`, and S3 requests it signs itself) | `proxmox_nodes` |
| `usb_port_disable` | A udev rule that, when a listed USB controller appears bound to `xhci_hcd`, starts a service binding it afresh and disabling the listed ports, whose phantom devices would kill it, before Proxmox starts its guests | `usb_port_disable` |
| `eos` | An Arista switch's whole running configuration, replaced in one EOS configuration session | `eos` |
| `ciscosmb` | A Cisco SG300's running configuration, converged to the declared one and saved | `ciscosmb` |

Shared roles live in [`ansible-common/roles/`](../ansible-common/README.md),
which `ansible.cfg` lists after `roles/`.
`site.yml` is the stage's only playbook: every play converges hosts to the
declared state and is safe to rerun, and deliberate operations such as rolling
reboots or release upgrades are not playbooks. Package updates come from each
host's own automatic updater (unattended-upgrades, dnf-automatic).

## Running

Ansible reads `ansible.cfg` from the current directory, so run from this one:

```bash
go tool task ansible-hardware:init              # installs the collections (an install: ask first)
go tool task ansible-hardware:syntax
go tool task ansible-hardware:check LIMIT=<node> -- --diff
# The SG300s are a step of their own, run inside bin/with-switch-keys:
go tool task ansible-hardware--switches:check -- --diff
cd ansible-hardware && ansible-inventory --graph && ansible-lint --offline
```
