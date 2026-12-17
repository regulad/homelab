# cr1000 (Verizon CR1000B)

The `.tf` files are the source of truth for the configuration of the Verizon CR1000B, the
ISP's router, which holds the WAN, the router advertisements that give the LAN its GUAs and
the port forwards from the internet. Each resource is one settings page of its web interface,
or one of its rule tables:

| Location | Configuration |
|---|---|
| `wifi.tf` | The `WahleNet` network on all three bands with SON on, the radios, the guest and IoT networks (off), WPS (off), and traffic prioritization |
| `firewall.tf` | The firewall's levels, SIP ALG, UPnP, the DMZ (off), the firewall log, and the access control, network object, schedule and parental control tables, each kept empty |
| `rules.tf` | The services forwards name, the IPv4 port forwards and their IPv6 pinholes, and port triggering and static NAT (none) |
| `network.tf` | The router's DNS records and rebind protection, dynamic DNS (none), its DHCP server (off), reservations (none), and the static routes and IGMP snooping |
| `connections.tf` | The LAN, the WAN, the Ethernet ports, the coax LAN, and IPv6 |
| `system.tf` | System Settings, the date and time, remote administration (off) and the LED |
| `locals.tf`, `oracle.tf`, `variables.tf` | The homelab's addresses, from `ansible-generated`'s `group_vars/all.yml`, tailscalerouter's and `tofu/shared`'s; `tofu/oracle`'s outputs, with its state passphrase as an input |
| `providers.tf`, `versions.tf`, `tofu.rc` | The router's address, the pinned version and where it is installed from |
| `state.tf` | Enforced state encryption and its passphrase input |

A rule table's resource owns the whole table, so an empty one keeps the router without any:
that is how the parental controls and schedules stay off. Verizon's app owns the router's
parental controls (its `HNP_Enable`), and `cr1000_parental_controls` refuses any change while
it does.

The static routes come from their sources: the tailnet's ranges from `tofu/shared`, the
wahlecloud VCN's services subnet from `tofu/oracle`'s outputs, both through tailscalerouter,
and the LAN's ULA /64 through arawi. The IPv6 pinholes name LAN hosts by their GUAs, which
come from the prefix Verizon delegates and rotates, so they are state (AGENTS.md: Addresses
given by DHCP are state). Each pinhole gives the LAN's subnet ID and the host's EUI-64 interface
ID instead, which the provider composes with the router's current delegated prefix at each
apply: neither the configuration nor the state holds the address, and a plan after a rotation
moves the pinholes. The router never does it itself: its firmware keeps each pinhole's address
as stored, and once a host's old GUA is gone, it opens only that stale one. The factory services (FTP, HTTP,
and the rest) are left as the router has them, `factory_services` being unset, and so are the
per-device settings, which `cr1000_device` would hold one device at a time.

## Provider

The provider is our own, [`regulad/terraform-provider-cr1000`](https://github.com/regulad/terraform-provider-cr1000),
under the address `registry.opentofu.org/regulad/cr1000`. It drives the API the router's web
interface uses, sends what each page's own save sends, and signs out after every operation. It
is on no registry: the mirror at `https://opentofu.regulad.xyz/`, built from
[`regulad/opentofu-registry`](https://github.com/regulad/opentofu-registry)'s `providers.toml`,
serves it, and `tofu.rc`, which `prepare.sh` selects, installs it from there alone.
`tofu providers lock` ignores the CLI configuration, so the lock file is written with
`-net-mirror=https://opentofu.regulad.xyz/`, for Linux and macOS on amd64 and arm64.

The provider reaches the router at `lan_upstream_router`'s IPv4 address in
`ansible-generated`'s `group_vars/all.yml`, as the router has no ULA. It verifies the router's
certificate against Verizon's root CA under the name the certificate carries,
`mynetworksettings.com`.

## Credentials

The router's administrator password is `CR1000_PASSWORD` in `provider.sops.env`, which
`prepare.sh` exports. The write-only secrets (the Wi-Fi passphrases, the administrator and
MoCA passwords) are left unset, so none of them is ever written; setting one with a new
`<name>_wo_version` would. System Settings allows ten concurrent sessions, as Parker decided,
so that a plan's sessions, one per resource and each signed out, never lock the web interface
out.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/cr1000/prepare.sh       # selects tofu.rc, exports the password and backend credentials, decrypts inputs
tofu -chdir=tofu/cr1000 init -input=false -lockfile=readonly
tofu -chdir=tofu/cr1000 validate
tofu -chdir=tofu/cr1000 plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs
`tofu`. It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`.

State and saved plans use enforced AES-GCM encryption. Never lose the passphrase. A new one
rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before
it as the fallback that reads older state. State is remote, in the `homelab-tofu-state`
bucket that `tofu/oracle` manages, under the key `cr1000/terraform.tfstate`, with S3-native
locking. The backend's credentials come from `tofu/shared/backend.sops.env`, which
`prepare.sh` exports. `oracle.tf` reads `tofu/oracle`'s state with its passphrase, which
`prepare.sh` adds to the decrypted inputs from `tofu/oracle/secrets.sops.json`.

## Changes and adoption

A change is written as its page saves it, with the page's own action, and the router applies
it as it would from the page: a Wi-Fi change restarts the radios it touches, and a change to
the LAN or the WAN reconfigures them. Destroying a resource only removes it from state: the
router keeps its settings.

The configuration was imported into the remote state, matching the router's settings as its
web interface shows them, and the import blocks removed after the adoption apply. A plan is now
a no-op. Every mutation or state change needs Parker's explicit approval.
