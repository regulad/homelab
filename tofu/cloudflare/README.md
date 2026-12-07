# cloudflare (Cloudflare)

The `.tf` files are the source of truth for the Cloudflare account `regulad`: its five zones
and their DNS records, the DNSSEC of `regulad.xyz`, `nefumllc.com` and `regulad.net`, the
settings in which `regulad.xyz` differs from a new zone, the `git` tunnel and its routes, the
`mta-sts`, `autoconfig`, `redirect` and `well-known` Workers, the account's API tokens, and
the DKIM keys mail signs with.

| Location | Configuration |
|---|---|
| `zone-<zone>.tf` | Each zone, its DNSSEC where it is signed, and its DNS records; `zone-regulad.xyz.tf` also holds its settings |
| `tunnel-git.tf` | The `git` tunnel, which cloudflared on `git.regulad.internal` runs, and its routes |
| `worker-mta--sts.tf` | The `mta-sts` Worker, which serves the MTA-STS policy at `mta-sts.` in each zone mail receives for |
| `worker-autoconfig.tf` | The `autoconfig` Worker, which serves Mozilla's autoconfig file, mail's IMAP and SMTP settings, at `autoconfig.` in each zone mail receives for |
| `worker-redirect.tf` | The `redirect` Worker, which sends the apex and `www` host of each parked zone, `www.regulad.net`, `regulad.xyz` and its `www` host, `t.regulad.xyz`, and every name in each zone that has no records of its own (through the zone's proxied wildcard AAAA) to `regulad.net`, with `utm_source=redirect`, `utm_medium=referral` and the host as `utm_campaign` wherever the incoming link sets none of its own |
| `worker-well--known.tf` | The `well-known` Worker, which answers every path under `regulad.xyz`'s `/.well-known/`: Matrix's discovery files for the server name `regulad.xyz`, and a 400 for any other path |
| `tokens.tf` | The account's API tokens, other than this root's own |
| `dkim.tf` | The DKIM keys mail's Rspamd signs and ARC-seals with in each zone mail receives for, by selector, and their TXT records |
| `oracle.tf` | `tofu/oracle`'s outputs, read from its state |
| `vercel.tf` | `tofu/vercel`'s outputs, read from its state: the addresses Vercel recommends for `regulad.net`'s apex |
| `moved.tf` | Every past address move, so old states and backups still plan cleanly |
| `locals.tf` | The account ID, every zone and the zones mail receives for, the MTA-STS policy with its id, and the TLS-RPT reporting address |
| `providers.tf`, `versions.tf` | Provider settings and pinned versions |
| `state.tf` | Enforced state encryption with its passphrase input, and `tofu/oracle`'s and `tofu/vercel`'s passphrases for reading their states |

## DNS records

Each record's label is `<zone>_<name>_<type>`, its zone and name written with `_` for each
`.` and `-`, a name's leading `_` dropped, `*` written `wildcard`, and the name left out at
the apex: `regulad_xyz_mail_a`, `regulad_xyz_dmarc_txt`. Where a name and type repeat, a
suffix says which record it is (`regulad_xyz_txt_spf`), and a record whose name changes with
its value is labelled for its role (`regulad_xyz_email_dkim_cname`). A `ttl` of 1 is
Cloudflare's automatic TTL.

Names are built from their zone's name, and a record pointing at a host declared here
references that record. The OCI instances' A and AAAA records and each zone's Email Delivery
DKIM record read their values from `tofu/oracle`'s outputs, so no GUA is written here, and
`regulad.net`'s apex A records read Vercel's recommendation from `tofu/vercel`'s. After an apply
to either root changes one, apply this root for its records to follow; the pipeline plans it
after both.

No HTTP traffic reaches a host of ours through Cloudflare's proxy: every record that points
at a host's web server is DNS-only, and so is every new one. The proxy carries HTTP only for
what Cloudflare itself serves: the Workers, on their custom domains and on each zone's
wildcard AAAA, which is proxied only so that the `redirect` Worker's route takes the zone's
names that have no records of their own. The `git` tunnel's `git-ssh.regulad.xyz` is proxied
too, but carries SSH, to Forgejo. The wildcard routes rely on this. A route matches every
proxied host in its zone, so only the other Workers' custom domains and the tunnel's host
need routes of their own (`redirect_route_exceptions` in `worker-redirect.tf`).

## DKIM

Each zone mail receives for has a DKIM key here, a `tls_private_key` (RSA, 2048 bits) in
this root's encrypted state, named by its selector, `mail<YYYYMMDD>` for the day it was made,
with its TXT record. The `dkim_keys` output hands mail each zone's last selector and its key,
which mail's Rspamd signs and ARC-seals with; it signs only while the record in DNS matches
its key (`check_pubkey`). To rotate a zone's key, add a new selector after its current one in
`local.dkim_selectors` and apply here, which publishes the new key; then apply mail, which
signs with it; then, once mail's queue holds nothing signed with the old key, remove the old
selector and apply here again, which deletes its key and record.

`regulad.xyz` declares only the settings in which it differs from a new zone, as
`regulad.net` showed on 2026-11-04; the other four zones use the new-zone settings, and none
of their settings is declared. A change to an undeclared setting shows in no plan.

## Credentials

Cloudflare's API accepts only bearer secrets: API tokens, or a user's legacy Global API Key,
which carries all of that user's access. OpenTofu uses an account-owned API token, which
belongs to the account rather than to a user. It is in `provider.sops.env`, which `prepare.sh`
exports as `CLOUDFLARE_API_TOKEN`. Deleting it under Manage Account → API Tokens revokes it.

Every other Cloudflare token, the homelab's and Parker's projects' alike, is an account-owned
token in `tokens.tf`, one per task, which this root issues and passes on through its outputs;
replacing it (`tofu apply -replace`) rotates it. No user (profile) token is used; a consumer
found to need a token gets its own here.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/cloudflare/prepare.sh       # exports the API token and backend credentials, decrypts inputs
tofu -chdir=tofu/cloudflare init -input=false -lockfile=readonly
tofu -chdir=tofu/cloudflare validate
tofu -chdir=tofu/cloudflare plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs `tofu`.
It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`, adding `tofu/oracle`'s state passphrase from
`tofu/oracle/secrets.sops.json` and `tofu/vercel`'s from `tofu/vercel/secrets.sops.yaml`, their
only copies.

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
State is remote, in the `homelab-tofu-state` bucket that `tofu/oracle` manages, under the key
`cloudflare/terraform.tfstate`, with S3-native locking. The backend's credentials come from
`tofu/shared/backend.sops.env`, which `prepare.sh` exports; `oracle.tf` and `vercel.tf` read `tofu/oracle`'s and `tofu/vercel`'s
state with them.

## Not managed here

| What | Why, or who owns it |
|---|---|
| `ingress.regulad.xyz` and `dodo.regulad.xyz`, A and AAAA | The `cloudflare-ddns` container on each host keeps them current; their home IPv6 prefix rotates |
| `git.regulad.xyz`'s HTTPS record | Caddy on ingress publishes it with its ECH keys, which it rotates |
| `_acme-challenge` TXT records | ACME clients create and delete them for DNS-01 challenges |
| `google-site-verification` TXT records at each zone's apex | `tofu/searchconsole`, which publishes `tofu-searchconsole`'s with its own token from `tokens.tf`; the `zones` output gives it each zone's ID |
| `regulad.xyz`'s `http_config_settings` ruleset | It holds no rules |
| The `homelab-tofu` API token | This root's own credential, in `provider.sops.env`, created by hand like `svc-tofu-state`'s key, so that no apply can change or revoke the access it runs with. It holds every permission group, on the account and on all its zones |
Discovery output stays local in `docs/snapshot/cloudflare/`. Every mutation or state change
needs Parker's explicit approval.
