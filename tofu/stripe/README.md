# stripe (Stripe)

The `.tf` files are the source of truth for the Stripe account regulad.xyz, in both of
its modes: its sandbox mirrors live, apart from webhook endpoints that only production
can verify.

| Location | Configuration |
|---|---|
| `account.tf` | The account's publishable keys, one per mode, and the `publishable_key` output of the selected one |
| `product-<name>.tf` | One file per product: the product, then its prices |
| `portal-<name>.tf` | One file per customer portal configuration, with the output that carries its ID |
| `webhook-<name>.tf` | One file per webhook endpoint, live only where its target is production, with the output that carries its signing secret |
| `providers.tf`, `versions.tf` | Provider auth, by workspace, and pinned versions |
| `variables.tf` | Each mode's restricted key |
| `restricted-keys.sops.yaml` | Apps' own restricted keys, by app, which `ansible-generated` reads; no OpenTofu input |
| `state.tf` | Enforced state encryption and its passphrase input |

The provider is Stripe's own, `stripe/stripe`. Its repository carries no licence file, so
OpenTofu's registry shows no docs for it; they are at docs.stripe.com/terraform and in the
provider's repository.

## Workspaces

One configuration serves both modes, each with its own state in an OpenTofu workspace:
`sandbox` and `live`. The `sandbox` workspace is precisely what Stripe calls the account's
**Test mode**, whose keys start `rk_test_`, `sk_test_` and `pk_test_`. It is not one of the
environments the Dashboard lists under Sandboxes. `live` is the account's live mode. The provider takes the selected workspace's key, so a key never
meets the other mode's state; the `default` workspace has neither a key nor a publishable
key, so a plan there fails. Every change goes to `sandbox` first and then to `live`, each from a plan saved at
the same commit and named for its workspace, `docs/snapshot/stripe.<workspace>@<commit>.tfplan`.

The selected workspace lives in `.terraform/environment`, and nothing in a `plan` or
`apply` command shows it: check it with `tofu -chdir=tofu/stripe workspace show` before
each, and `prepare.sh` prints it. alock locks and records the root as a single target, so
the two workspaces never apply at once, and its record of the last applied commit covers
both.

State sits at `stripe/<workspace>/terraform.tfstate` in the state bucket.

## Doppelganger

Doppelganger bills through this account: the products Doppelganger Plus and Doppelganger
Pro, each with a monthly USD price the app finds by its lookup key; its customer portal
configuration, in which customers switch between the two; and, in live only, the webhook
endpoint that sends doppelgangerhq.com subscription changes. A price's amount
cannot change, so a new price replaces it, made before the old one goes and taking its
lookup key over as it is created (`transfer_lookup_key`, which no state keeps).

`ansible-generated` renders the `live` workspace's `publishable_key`,
`doppelganger_webhook_secret` and `doppelganger_portal_configuration` outputs into
doppelgangerhq.com's `web.env`, as `NEXT_PUBLIC_STRIPE_PUBLISHABLE`, `STRIPE_WEBHOOK_SECRET`
and `STRIPE_PORTAL_CONFIGURATION`, through the
`cloud.terraform.tf_output` lookup, which needs this root's `prepare.sh` sourced. Stripe returns the secret only when the endpoint is created,
so a replaced endpoint reaches the app at the next `site.yml` run on that host. The app's
own key, `STRIPE_SECRET`, is a restricted key made in the Dashboard, as no API makes keys,
and kept here in `restricted-keys.sops.yaml` as `restricted_keys.doppelganger`, which
`ansible-generated` reads with a `community.sops.sops` lookup. To rotate it, roll it in the
Dashboard, put the new key in that file, and run `site.yml` on doppelgangerhq.com.

## Credentials

OpenTofu authenticates with `homelab-tofu`, a restricted key in each mode, created under
Developers → API keys. Each has Write on every permission, as the root may manage anything
the provider can. Being its own key, it can be revoked without touching the keys apps use.
Both keys are in `secrets.sops.yaml`, as `api_keys.live` (`rk_live_…`) and
`api_keys.sandbox` (`rk_test_…`); a validation refuses them swapped.

Stripe allows 25 read requests a second in a sandbox and 100 in live mode. Its docs advise
`-parallelism` between 2 and 5 once the root holds many resources.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/stripe/prepare.sh       # exports backend credentials, decrypts inputs, prints the workspace
tofu -chdir=tofu/stripe init -input=false -lockfile=readonly
tofu -chdir=tofu/stripe workspace select sandbox   # or live
tofu -chdir=tofu/stripe validate
tofu -chdir=tofu/stripe plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs
`tofu`. It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`, which holds the state passphrase and both keys.

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
The backend's credentials come from `tofu/shared/backend.sops.env`, which `prepare.sh`
exports.

Every mutation or state change needs Parker's explicit approval.
