# searchconsole (Google Search Console)

The `.tf` files are the source of truth for Parker's domains in Google Search Console. Every
Cloudflare zone is a Domain property, verified by `tofu-searchconsole`, `tofu/gcp`'s service
account, through a DNS record of its own, with Parker's Google account added as an owner.

| Location | Configuration |
|---|---|
| `domains.tf` | For each zone: `tofu-searchconsole`'s verification token, its TXT record at the zone's apex, its verified ownership, and Parker as an owner |
| `gcp.tf` | `tofu/gcp`'s outputs, read from its state: `tofu-searchconsole`'s address, key ID and key |
| `cloudflare.tf` | `tofu/cloudflare`'s outputs, read from its state: every zone's ID, and this root's DNS token |
| `providers.tf`, `versions.tf` | The credentials and the pinned versions |
| `state.tf` | Enforced state encryption, with its passphrase input and `tofu/gcp`'s and `tofu/cloudflare`'s passphrases for reading their states |
| `moved.tf` | Every past address move, so old states and backups still plan cleanly |

## Ownership

The Site Verification API verifies only the account that calls it, so `tofu-searchconsole` is
each domain's verified owner. It proves that with a token of its own, which Google issues for
it and this root publishes as a TXT record at the zone's apex. Search Console checks the record
from time to time, and ownership lapses some time after it is gone.

Parker's account is added to each domain's owners by `tofu-searchconsole`. Since it holds no
token of its own there, Search Console counts it as a delegated owner: it has every owner's
permissions, but it lasts only while a verified owner does. Search Console's help says that
once every verified owner is gone, delegated owners and users lose access after a grace
period. Any owner can remove a delegated owner.

Being added as an owner doesn't put a domain in Parker's own property list. He adds it once
in Search Console (Add property, Domain), which finds his ownership and skips verification,
as it did for the five zones on 2026-12-07.

A domain that leaves the zones (`tofu/cloudflare`'s `zones` output) loses its record and its
owner entry, while its verification is only dropped from state (`deletion_policy = "ABANDON"`).
Google refuses to delete a domain's verification while its record is still published, and
OpenTofu would ask it to before deleting the record. Google's next check after the record is gone ends
`tofu-searchconsole`'s ownership.

## Why this root also uses the Cloudflare provider

A token belongs to the account that asks for it: the record must be published after this root
asks for its token, and verification can only follow the record. Were the records
`tofu/cloudflare`'s, each root would need the other's apply first. So this root publishes them
itself, with a token `tofu/cloudflare` issues for it (`tokens.tf`), DNS Write on every zone,
the same as the hosts' tokens. Every other record in those zones stays `tofu/cloudflare`'s.

## Credentials

OpenTofu works as `tofu-searchconsole`, a service account of `tofu/gcp`'s in the project
`regulad`, which enables the Site Verification API. Its key, whose private half Google never
had, is generated in `tofu/gcp`, which uploads its certificate. `providers.tf` assembles the key
file Google would otherwise hand out, in memory, from `tofu/gcp`'s sensitive
`tofu_searchconsole` output, and asks only for the API's own scope,
`https://www.googleapis.com/auth/siteverification`, which the provider's default scopes lack.
Deleting the key from the account revokes it; replacing it in `tofu/gcp` rotates it.

The Cloudflare token is the `searchconsole` entry of `tofu/cloudflare`'s sensitive
`dns_tokens` output; replacing it there rotates it.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/searchconsole/prepare.sh       # exports the backend credentials, decrypts inputs
tofu -chdir=tofu/searchconsole init -input=false -lockfile=readonly
tofu -chdir=tofu/searchconsole validate
tofu -chdir=tofu/searchconsole plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs `tofu`.
It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`, adding `tofu/gcp`'s and `tofu/cloudflare`'s state passphrases from
their own encrypted files, their only copies. The pipeline's step is `searchconsole`, after
`gcp` and `cloudflare`.

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
State is remote, in the `homelab-tofu-state` bucket that `tofu/oracle` manages, under the key
`searchconsole/terraform.tfstate`, with S3-native locking. The backend's credentials come from
`tofu/shared/backend.sops.env`, which `prepare.sh` exports.

## Not managed here

Search Console's own API has resources only for properties, submitted sitemaps, search
analytics and URL inspection, and no provider manages the first two yet. Everything else is
in Search Console alone. OpenTofu manages only what it declares, so these need no
configuration to be left alone.

| What | Where it is set |
|---|---|
| The properties in `tofu-searchconsole`'s own Search Console list, and submitted sitemaps | Search Console's API (`sites`, `sitemaps`), which no provider covers yet |
| Users with Full or Restricted permission | Search Console, Settings, Users and permissions |
| Removals, change of address, disavowed links, bulk data export, the Google Analytics link | Search Console |

Every mutation or state change needs Parker's explicit approval.
