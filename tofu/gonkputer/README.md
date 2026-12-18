# gonkputer (Proxmox VE and Ceph)

The `.tf` files are the source of truth for the `gonkputer` cluster: its guests and the
cluster-wide settings, including Ceph, that `bpg/proxmox` supports. This is the first, descriptive pass. It
mirrors the live configuration, including its known warts, so adoption changed almost nothing.
Fixes follow as separate, reviewed changes. `gonkputer` has one node, `prodingus`.

| Location | Configuration |
|---|---|
| `vm-<name>.tf`, `lxc-<name>.tf` | One file per guest: the VM or container, then its HA resource and firewall where present |
| `cluster.tf` | Datacenter options and the custom CPU model `RYZEN-Vermeer-v3` |
| `firewall.tf` | Cluster-wide firewall options, and the security groups guests share: `mdns`, `udp` and `internet-only` |
| `ha.tf` | HA rules; each HA resource lives with its guest |
| `ceph.tf` | The Ceph pools `rbd_ssd` and `rbd_cmr`, the CephFS `cephfs`, and the MDS daemons `prodingus`, `prodingus1` and `prodingus2` |
| `storage.tf` | The storages: `local` and `local-lvm` on the node, `rbd`, `rbd_cmr` and `cephfs` on Ceph, and `pbs`, Proxmox Backup Server on the pbs container |
| `mappings.tf` | PCI, USB and directory resource mappings |
| `backup.tf` | The daily backup job, to Proxmox Backup Server |
| `access.tf` | The LDAP realm `home.arpa` and its single ACL |
| `snippets.tf`, `snippets/<storage>/` | Hookscripts and cloud-init vendor files, byte for byte |
| `locals.tf` | Values shared across files: the guest tag names in `local.tags`, and `tofu/shared`'s constants, such as the tailnet's ranges, through `module.shared` |
| `providers.tf`, `versions.tf`, `tofu.rc` | Provider auth, pinned versions, and the CLI configuration with the provider mirror |
| `state.tf`, `variables.tf` | Enforced state encryption and the sensitive inputs |

A `-` inside a guest name is written as `--` (`vm-resolute--template.tf`).

## Writing the configuration

- **References over literals:** VMs reference the custom CPU model's `cputype` and the
  hardware mappings by name. HA resources reference their guest's `vm_id`, and HA rules
  reference the HA resources they cover.
- **Snippet IDs stay literal.** `vendor_data_file_id` forces replacement, and a reference to a
  file that is still to be created is unknown at plan time. Guests that use a snippet name its
  file resource in `depends_on` instead.
- **Proxmox's defaults, not the provider's.** Where a setting is unset live and the provider's
  default differs from Proxmox's effective value, the configuration writes Proxmox's value
  explicitly, with a comment. This covers VM 100's firewall options (the provider defaults
  `ndp` off and `radv` on), the cluster firewall's output and forward policies, and VM 129's
  `scsi_hardware = "lsi"` (the provider defaults to `virtio-scsi-pci`).
- **No generated values.** Guests don't state `vm_id`, and disks don't state
  `path_in_datastore` or `file_format`: Proxmox generated them, and state tracks them. HA
  resources, firewall options and the backup job's exclusions reference a guest's `vm_id`.
- **Container CPUs:** every container sets `cores = local.cpu_threads`, the node's 32
  logical CPUs, and caps CPU time with `limit`. The provider cannot leave `cores` unset
  (which Proxmox treats as every core): it reads a missing `cores` as 1 and sends 1 whenever
  the `cpu` block changes.
- **Tags and VMIDs:** every guest carries the tag `terraform`. Containers that need the
  x86-64-v3 microarchitecture level carry `amd64v3`: the HA rule `amd64v3` in `ha.tf` keeps
  them on the nodes in `local.amd64v3_nodes`, and their `ansible_host` lists the tag as a
  group, so only they get Ubuntu's amd64v3 builds. The rule finds them through
  `local.ha_containers`, which lists every container with an HA resource. Tag names come
  from `local.tags` in `locals.tf`. The cluster's `next_id` starts at 200, so new guests
  are set apart from the adopted ones, whose IDs are below 200
  or 8000.
- **VM 100 never reboots on its own:** its passed-through AMD GPU does not reset properly when
  the KVM host detaches and re-attaches it. It sets `reboot_after_update = false`, and is
  restarted by rerooting or with a host reboot.
- **Firewall bypass:** VMs 100, 101 and 108 and the containers softether and tailscalerouter
  have `firewall = false` on their NICs, so their traffic never passes a firewall bridge.
  VM 100's firewall options, adopted with it, stay disabled.
- **Internet-only guests:** peppercord and cordpepperer run public Discord bots that
  connect wherever their users ask, so their rules list the `internet-only` security
  group: new connections reach the internet, and of internal addresses only arawi's DNS,
  mail's submission port and clamd's port. Over IPv6 it rejects the ULAs and OCI's
  pubsub subnet, and leaves the LAN's GUAs to the firewalls of the hosts holding them.
  The bots' own Podman networks are IPv4-only, so the bots reach no IPv6 address at all.
  Both hosts are also on the tailnet as `tag:ci-server-peppercord`, whose traffic the
  group sees only encapsulated: the tailnet's policy gives that tag no grant of its own,
  and the hosts accept no subnet routes, so nothing internal opens to the bots that way.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/gonkputer/prepare.sh       # selects tofu.rc, exports the API token, decrypts inputs
tofu -chdir=tofu/gonkputer init -backend=false -input=false -lockfile=readonly
tofu -chdir=tofu/gonkputer validate
tofu -chdir=tofu/gonkputer plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs
`tofu`. It needs `sops`, `jq` and `git`. It exports `PROXMOX_VE_API_TOKEN` from
`provider.sops.env` into that shell only, and sets `TF_CLI_CONFIG_FILE` to this root's
`tofu.rc`. It decrypts `secrets.sops.json` into the ignored `secrets.auto.tfvars.json`,
with `tofu/oracle`'s state passphrase: the file holds this root's passphrase. Guest
firewalls admit the LAN by its ULA, the canonical IPv6 range of its hosts, and, best
effort, by the GUA /64 the ISP's router delegates, which rotates: `locals.tf` reads it
from the addresses arawi's agent reports at each refresh, and nothing stores it. OCI's
pubsub subnet's /64, which they admit too, comes from `tofu/oracle`'s `tailnet` output
(`oracle.tf`). `local.nodes` in
`locals.tf` names each node by its tailnet name, which is the provider's endpoint (port
8006, through Tailscale Serve) and its SSH address (it uploads snippets over SSH as root,
through the operator's SSH agent).

The provider is pinned in `versions.tf` to a release from the OpenTofu registry, which
`tofu.rc` lists first. Its mirror, `https://opentofu.regulad.xyz/`, serves a build under
the official address when the root pins one; `tofu providers lock` ignores the CLI
configuration, so lock such a build with `-net-mirror=https://opentofu.regulad.xyz/`.

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
State is remote, in the `homelab-tofu-state` bucket that `tofu/oracle` manages, under the key
`gonkputer/terraform.tfstate`, with S3-native locking. The backend's credentials come from
`tofu/shared/backend.sops.env`, which `prepare.sh` exports.

## Adoption

All 86 adopted resources, including the 9 Ceph objects, were imported into the remote state,
and the import blocks were removed after the adoption apply. That apply changed nothing live
except:

- the snippet files, uploaded over their identical live copies (an import records neither
  content nor mode, so the files are created instead);
- `100.fw` and `cluster.fw`, which gain explicit lines for Proxmox's effective defaults;
- VM 129's config, which gains `scsihw: lsi`, its current default.

It also recorded the 20 containers' `vm_id` and `timeout_start` in state, with no API call,
and rebooted VM 129 to apply `scsihw`. A plan is now a no-op. Every adopted resource carries
`prevent_destroy = true`.

## Not managed here

| What | Why, or who owns it |
|---|---|
| Node network, DNS, hosts, time, APT, node options, host firewall | Ansible, with the hardware hosts |
| Users and groups | The `home.arpa` realm sync |
| The `root@pam!homelab` API token | A credential: `ansible-hardware`'s `maintenance.yml --tags proxmox-api-token` regenerates its secret and writes it to `provider.sops.env` |
| LDAP bind password, cloud-init passwords | Never returned by Proxmox; kept out of the repository |
| `.mgr` and the RGW pools | Created outside Proxmox; not described |
| Ceph monitors, managers and OSDs, Ceph configuration, and CRUSH rules | No provider resource; CRUSH rules can only be observed in Proxmox |
| Notification endpoint `mail-to-root` and `default-matcher` | No provider resource |
| The scheduled realm-sync job | `proxmox_realm_sync` only triggers a one-off sync |
| Datacenter `location`, `registered-tags`, `user-tag-access`, `webauthn` | Not in `proxmox_cluster_options` |

Discovery output, including `SUMMARY.md`, stays local in `docs/snapshot/gonkputer/`. Every
mutation or state change needs Parker's explicit approval. Cluster firewall, network and Ceph
changes also wait for a confirmed LAN or console path to the node.
