# airport (AirPort Extreme)

The `.tf` files are the source of truth for the configuration of the AirPort Extreme
802.11ac (A1521, firmware 7.9.1), the Wi-Fi access point on switch070e26's gi6, which
bridges its clients onto the LAN. Each resource is one part of its configuration, as
AirPort Utility groups it:

| Location | Configuration |
|---|---|
| `base-station.tf` | Its name, AirPort Utility's Base Station tab |
| `internet.tf` | How its WAN port connects: by DHCP, with IPv6 configured automatically |
| `wireless.tf` | The `WahleNet` network on both radios, and the guest network, off |
| `network.tf` | Bridge mode, access control and the Network Options; the IPv6 firewall's entries and timed access control |
| `imports.tf` | The adoption's import blocks, removed after the adoption apply |
| `providers.tf`, `versions.tf`, `tofu.rc` | The AirPort's address, the pinned version and where it is installed from |
| `state.tf` | Enforced state encryption and its passphrase input |

## Provider

The provider is our own, [`regulad/terraform-provider-airport`](https://github.com/regulad/terraform-provider-airport),
under the address `registry.opentofu.org/regulad/airport`. It speaks the AirPort
Configuration Protocol on TCP port 5009, as AirPort Utility does, and implements only bridge
mode. It is on no registry: the mirror at `https://opentofu.regulad.xyz/`, built from
[`regulad/opentofu-registry`](https://github.com/regulad/opentofu-registry)'s `providers.toml`,
serves it, and `tofu.rc`, which `prepare.sh` selects, installs it from there alone.
`tofu providers lock` ignores the CLI configuration, so the lock file is written with
`-net-mirror=https://opentofu.regulad.xyz/`, for Linux and macOS on amd64 and arm64.

The provider reaches the AirPort at `parkers-airport-extreme.regulad.internal`, the name
arawi's DNS gives its DHCP static mapping, which resolves to its ULA and to 10.23.2.37
(`lan_airport_extreme` in `ansible-generated`'s `group_vars/all.yml`). It tries the ULA
first, and falls back to IPv4 where there is no IPv6 route, as from WSL.

## Credentials

The AirPort's password is the `WahleNet` network's, `wifi_psks.WahleNet` in
`ansible-common/group_vars/all.sops.yml`, which `prepare.sh` exports as `AIRPORT_PASSWORD`.
The base station and the network's password attributes are write-only and left unset, so
neither password is ever written; setting one with a new `password_wo_version` would.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/airport/prepare.sh       # selects tofu.rc, exports the password and backend credentials, decrypts inputs
tofu -chdir=tofu/airport init -input=false -lockfile=readonly
tofu -chdir=tofu/airport validate
tofu -chdir=tofu/airport plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs
`tofu`. It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`.

State and saved plans use enforced AES-GCM encryption. Never lose the passphrase. A new one
rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before
it as the fallback that reads older state. State is remote, in the `homelab-tofu-state`
bucket that `tofu/oracle` manages, under the key `airport/terraform.tfstate`, with S3-native
locking. The backend's credentials come from `tofu/shared/backend.sops.env`, which
`prepare.sh` exports.

## Changes and adoption

A change to a top-level setting applies at once; one to a radio's, the guest network's
included, re-initializes both radios, which drops Wi-Fi for 2 to 3 s. Destroying a resource
only removes it from state: the AirPort keeps its settings.

The configuration is adopted with the import blocks in `imports.tf`, which match the AirPort's
settings as AirPort Utility shows them. Every mutation or state change needs Parker's explicit
approval.
