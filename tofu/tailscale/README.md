# tailscale (Tailscale)

The `.tf` files are the source of truth for the tailnet regulad's configuration: its policy
file, its DNS configuration, its federated identities, the trust credentials with which
GitHub Actions runs act on the tailnet without a secret, and the OAuth client of the
`tailscale` role. The first three moved here from
[`regulad/tailscale-acls`](https://github.com/regulad/tailscale-acls), which is to be
retired.

| Location | Configuration |
|---|---|
| `acl.tf`, `policy.hujson.tftpl` | The policy file: the template is the policy, comments and all, with addresses filled in; and the tags it defines |
| `dns.tf` | The whole DNS configuration |
| `identity-<repository>.tf` | One federated identity per repository whose Actions use the tailnet |
| `oauth-client-<task>.tf` | One OAuth client per task of ours that calls Tailscale's API: `oauth-client-ansible.tf`, the `tailscale` role's |
| `oracle.tf` | `tofu/oracle`'s `tailnet` output: the VCN's services subnet and its resolvers |
| `outputs.tf` | `oauth_client_ids` and `audiences`, by repository, and the sensitive `ansible_oauth_client` |
| `locals.tf` | The tailnet's ID, GitHub's token issuer, and the resolvers' addresses |
| `providers.tf`, `versions.tf` | Provider auth and pinned versions |
| `provider.sops.env` | The provider's credential |
| `state.tf` | Enforced state encryption and its passphrase input |

A `-` inside a repository's name is written as `--` in its file name; resource labels
write it as `_`.

## Policy and DNS

`tailscale_acl` and `tailscale_dns_configuration` each replace the whole of what they
manage: anything left out is cleared. Tailscale validates the policy and runs its `tests`
before accepting it, so a failing test fails the apply and leaves the tailnet as it was.

The resolvers' addresses are written once, in `locals.tf`, and fill both `dns.tf` and the
policy's IP sets, hosts and tests, which open every nameserver to every node. The Oracle
VCN's come from `tofu/oracle`, derived from its encrypted IPv6 prefix, and arawi's and
cr1000b's from `ansible-generated`'s `group_vars/all.yml`. The policy holds no public IPv6
address literally: each is a template expression. The provider compares policies by their
canonical HuJSON, so indentation never shows as a change, but comments do. The template is
written in Tailscale's own canonical format, tabs and all, so that a change's plan shows the
lines it changes and no others.

## Identities

Each identity trusts GitHub's Actions token issuer, for runs of one repository's default
branch, by the token's `sub`, which names the repository and its owner by ID as well as by
name. Each run exchanges its token for a Tailscale access token with the identity's scopes:
`auth_keys` and its CI tag, for doppelganger, PepperCord and kodi-plugins, which join the
tailnet. An
identity's tags must exist in the policy's `tagOwners` before the identity can grant them,
so a new identity's tag goes into `policy.hujson.tftpl` first, or in the same change.

tailscale-acls' identity, which applied the policy and DNS from that repository, was
deleted with the repository's retirement rather than adopted.

`tofu/github` reads `oauth_client_ids` and `audiences`, and sets them as each repository's
`TS_OAUTH_ID` and `TS_AUDIENCE`. OAuth client IDs are no secret.

## The tailscale role's OAuth client

The `tailscale` role, in both Ansible stages, signs in to Tailscale's API as the `ansible`
OAuth client, with the scopes `auth_keys` and `devices:core`, to mint a one-off auth key for a
node it joins and to retag a joined node. It carries one tag alone, `tag:ansible`, which
`tagOwners` makes an owner of every other tag beside the admins: a client with several tags
may mint keys only for tags its own tags own, so it may assign every tag the policy defines.
The tag's name is `acl.tf`'s `ansible_tag`, which the template and the client read. The role reads the client's ID and
secret from the `ansible_oauth_client` output, on the operator's machine, and only when a node
needs either; it exchanges them for an hour's access token. The secret does not expire.
Replacing the client (`-replace=tailscale_oauth_client.ansible`) rotates it; the role's next
sign-in takes the new one. As both stages read this root, it runs before `ansible-hardware`
in the pipeline, with `tofu/oracle`, which it reads.

## Credentials

The provider authenticates with the tailnet's `homelab` API access token, in
`provider.sops.env`, its only copy, which `prepare.sh` exports as `TAILSCALE_API_KEY`.
Tailscale's API access tokens expire; a renewed one replaces that value.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/tailscale/prepare.sh    # exports the API token and backend credentials, decrypts inputs
tofu -chdir=tofu/tailscale init -input=false -lockfile=readonly
tofu -chdir=tofu/tailscale validate
tofu -chdir=tofu/tailscale plan -input=false -detailed-exitcode
```

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
State is remote, in the `homelab-tofu-state` bucket that `tofu/oracle` manages, under the key
`tailscale/terraform.tfstate`, with S3-native locking.

## Not managed here

| What | Why, or who owns it |
|---|---|
| kodi-plugins' `ci-kodi` auth key | Hand-made; it gives way to kodi-plugins' federated identity once its workflow uses that, and is then revoked |
| The `homelab` API access token | This root's own credential |
| Devices, their settings and their tags | The `tailscale` role, from each host's `tailscale_tags`; a tag must be in the policy's `tagOwners` before a device can carry it |

Every mutation or state change needs Parker's explicit approval.
