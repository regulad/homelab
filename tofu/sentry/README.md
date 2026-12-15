# sentry (Sentry)

The `.tf` files are the source of truth for the Sentry organization `regulad`: its team,
its projects with their client keys (DSNs), the projects' alerts, and their code mappings
with the GitHub repositories those link to. Its adoption is the
first, descriptive pass: it mirrors the live organization, so adopting it changes nothing.
Fixes follow as separate, reviewed changes.

| Location | Configuration |
|---|---|
| `team-regulad.tf` | The organization's one team, which holds every project |
| `project-<slug>.tf` | One file per project: the project, its client key, its alert with the default monitor the alert watches, and its code mapping, each where it has one |
| `integration-github.tf` | The GitHub integration `regulad`, read through a data source, and the repositories of it that the code mappings link to |
| `moved.tf` | Every past address move, so old states and backups still plan cleanly |
| `outputs.tf` | The `dsn` output: each project's DSN, from its Default key, by project slug |
| `locals.tf` | The organization's slug |
| `providers.tf`, `versions.tf` | Provider auth and pinned versions |
| `state.tf` | Enforced state encryption and its passphrase input |
| `org-tokens.sops.yaml` | The organization auth tokens repositories' workflows use, by their names in Sentry, `terraform-<repository>`, which `tofu/github` reads |

A `-` inside a project's slug is written as `--` in its file name
(`project-pheidippides--notify.tf`); resource labels write it as `_`.

The provider is `jianyuan/sentry`, a community provider that Sentry sponsors; Sentry
publishes none of its own. OpenTofu's registry holds no signing key for it, so `tofu init`
skips its signature check; the lock file's checksums still pin the build.

## Projects

Each project declares its name, slug, team and platform, and its key only its name. Every
other setting is Sentry's default, the same across the projects, and is left undeclared:
digests, resolve age, inbound filters, client security, highlighted tags, which follow the
platform, and each key's JavaScript loader. A change to one of those shows in no plan.
The one exception is doppelganger's web-crawler inbound filter, which is declared on
the app's behalf, so that turning it off shows in a plan.

No project has scrubbing settings of its own. The organization requires the data scrubber,
its default scrubbers and IP-address scrubbing, and Sentry applies each requirement to every
project, new ones included, whatever the project's own setting. None of it is managed here
yet (`versions.tf`).

Every project has an alert, and every alert emails the issue's owners, falling back to the
project's active members. All but doppelganger's are Sentry's default for a new project,
koala's, koala-vcam's and those of Warlock's four programs as copies declared here; doppelganger's, named `doppelganger-front`, fires at most once a day. Each alert watches its project's default issue-stream
monitor, read through the `sentry_project_issue_stream_monitor` data source. The
high-priority triggers have no native form in the provider, which passes them through as
`legacy_trigger_conditions`.

A project created here, rather than adopted, sets `default_key` and `default_rules` to
`false`, so that Sentry makes neither its own key named `Default` nor its own alert, and
the key and alert declared for it are its only ones: 30rock, 30rock-installer, beamdump, chronotv,
chronotv-installer, koala,
koala-vcam, landing, lime, ml4webedit, srtrelay-sync-frontend,
srtrelay-sync-frontend-installer, tinyxnb, warlock, warlock-extcap, warlock-installer and
warlockctl. Both take
effect only while the provider creates the project, when it deletes every key named
`Default`, before the declared key exists. Never set them on an adopted project, whose key
is the one Sentry made. Before upgrading the provider, check that it still deletes those keys
only on creation: an earlier build did on update too
(jianyuan/terraform-provider-sentry#603), which would delete their keys.

## Code mappings

Every project has a code mapping, which links the project's stack frames to its source in
a GitHub repository of the integration `regulad`. Sentry generated doppelganger's,
peppercord's and picture-triangulator's. picture-triangulator's repository is archived on GitHub, and
Sentry lists it as disabled.

The three pheidippides projects are Android apps in the doppelganger repository, under
`pheidippides/`. Their frames carry a Java module rather than a path, which Sentry turns
into one by writing each `.` as `/`, so each mapping maps its app's package to the
package's directory under `app/src/main/java`.

rosellaview's frames carry the absolute path of the checkout that built the app, as its
build rewrites neither its source map nor its native debug files. It has a mapping per
checkout: GitHub's runner for store builds, and the vega distrobox for development builds.
Each checkout's `third_party/UxPlay/`, a submodule whose source GitHub keeps only in
`regulad/UxPlay`, has a mapping of its own to that repository's `rosella` branch, which
Sentry tries first as its stack root is longer. Its other submodules are upstream
repositories, beyond the GitHub integration, which reaches only regulad's own, so their
frames stay unlinked.

koala's and warlock's native frames carry the absolute path that their PDBs record, of the
Windows checkout that built the app. Each has a mapping per checkout, GitHub's Windows
runner for release builds and the development checkout for development builds, each stack
root written as Windows writes the path: Sentry matches a stack root as a literal prefix of
the frame's path, backslashes and case included, and turns `\` into `/` only in the path it
maps to. Each has a mapping of its own for each checkout's submodule, as rosellaview's
UxPlay has: koala's `third_party\warlock\`, whose `warlock-client` crate Koala builds, to
`regulad/Warlock`'s default branch, and warlock's `third_party\devourer\`, whose C library
`devourer-sys` builds, to `regulad/devourer`'s `warlock` branch. devourer is compiled by
MSVC through CMake rather than by rustc, and Warlock's PDB records its paths in the same
form as rustc's, `D:\a\Warlock\Warlock\third_party\devourer\…`, backslashes throughout.

warlock-extcap, warlock-installer and warlockctl, Warlock's other programs, are built from
the same checkouts as warlock, so each has warlock's two checkout mappings, from
`local.warlock_checkouts` in `locals.tf`. None of them builds devourer, so none has a
devourer mapping.

koala-vcam, Koala's virtual camera, `koala_vcam_source.dll`, is built from the same
checkouts as koala, so it has koala's two checkout mappings, from `local.koala_checkouts`
in `locals.tf`. It builds no `warlock-client`, so it has no Warlock mapping.

tinyxnb's frames, its Explorer thumbnail handler's and `xnb2png`'s, carry the absolute path
that their .NET PDBs record, of the Windows checkout that built them. It has a mapping per
checkout, GitHub's Windows runner for release builds and the development checkout for
development builds, from `local.tinyxnb_checkouts` in `locals.tf`, written as koala's and
warlock's are.

chronotv's frames, the OBS plugin's, and chronotv-installer's, its MSI's
custom actions', are C, built from the same checkouts, and carry the absolute path that
their PDBs record. Each has a mapping per checkout, GitHub's Windows runner for release
builds, OpenClockInject's included, and the development checkout for development builds,
from `local.chronotv_checkouts` in `locals.tf`, written as koala's and warlock's are.

beamdump's frames carry the absolute path that its PDBs record, of the Windows checkout
that built it. It has a mapping per checkout, GitHub's Windows runner for release builds
and the development checkout for development builds, from `local.beamdump_checkouts` in
`locals.tf`, written as koala's and warlock's are. It has no submodule, so it has no other
mapping.

srtrelay-sync-frontend's frames carry its Go module's path rather than the checkout's: the
installer's builder builds the frontend with `-trimpath`, which names each of the module's
files `github.com/regulad/srtrelay-sync-frontend/<path>`. Its one mapping maps that prefix
to the repository's root. srtrelay-sync-frontend-installer's frames, its MSI's custom
actions', a Rust DLL, carry the absolute path that their PDBs record. Only a tag's build,
on GitHub's Windows runner, has its DSN built in, so it has a mapping for that runner
alone, from `local.srtrelay_sync_frontend_checkouts` in `locals.tf`, written as koala's
and warlock's are. The repository, which Sentry's GitHub integration already held, was
imported.

30rock's frames carry its Go module's path rather than the checkout's: its builds use
`-trimpath`, which names each of the module's files `github.com/regulad/30rock/<path>`.
Its one mapping maps that prefix to the repository's root. 30rock-installer's frames, its
installer's, carry the absolute path that their PDBs record. Only a tag's build, on
GitHub's Windows runner, has its DSN built in, so it has a mapping for that runner alone,
from `local._30rock_checkouts` in `locals.tf`, written as koala's and warlock's are. The
repository, which Sentry's GitHub integration already held, was imported.

lime's frames carry the absolute path that its debug information records, of the Linux
checkout that built it. It has a mapping per checkout, GitHub's Linux runners for release
builds and the development clone for development builds, from `local.lime_checkouts` in
`locals.tf`.

ml4webedit's frames carry the paths its Vite source maps give each source, relative to the
repository's root, so its one mapping maps from the root to `regulad/ml4webedit`'s `main`;
landing's, from Next.js's, map the same way to `regulad/landing`'s `master`.

## DSNs

The `dsn` output gives each project's DSN, from its Default key, by project slug.
`ansible-generated` reads it as `sentry_dsns`, in its `group_vars/all.yml`, through the
`cloud.terraform.tf_output` lookup, on the operator's machine, so a run that renders one
needs this root's `prepare.sh` sourced. It delivers:

| Project | To |
|---|---|
| `peppercord` | `PEPPERCORD_SENTRY_DSN` in each PepperCord mirror's `.env` |
| `doppelganger` | `NEXT_PUBLIC_SENTRY_DSN` in doppelgangerhq.com's `web.env` |

A key replaced here reaches them at the next `site.yml` run on those hosts.

`tofu/vercel` reads it too, through `terraform_remote_state`, and sets landing's as its
Vercel project's `NEXT_PUBLIC_SENTRY_DSN` and ml4webedit's as its `VITE_SENTRY_DSN`, which
their builds read; their source keeps the same DSN as its default.

30rock's two programs, beamdump, koala, koala-vcam, lime, rosellaview, tinyxnb, ChronoTV's two, srtrelay-sync-frontend's two and Warlock's four build their DSNs into their source, so nothing here
delivers them; a key replaced here reaches them only through a change to that source.

## Organization tokens

The organization auth tokens that repositories' workflows create releases and upload debug
files with are issued by hand under Settings → Organization Tokens and kept in
`org-tokens.sops.yaml`, their only copy, under `org_tokens`, each under its name in Sentry,
`terraform-<repository>`. This root never reads them: `tofu/github`'s `prepare.sh` does, and sets each
as its repository's `SENTRY_AUTH_TOKEN`, as `tofu/vercel`'s does for a project Vercel builds, ml4webedit's or landing's,
as that project's `SENTRY_AUTH_TOKEN` environment variable. landing's token keeps its repository's
earlier name, `terraform-parkerwahle`. To rotate one, issue a new token under the same
name, put it in the file with `sops edit`, apply the root that sets it, then revoke the old token in Sentry.

## Credentials

OpenTofu authenticates as `homelab-tofu`, an internal integration in `regulad`, created
under Settings → Custom Integrations. Its token belongs to the organization rather than to a
user, reaches `regulad` alone, and cannot manage members. It holds these permissions:
Project and Team at Admin, Alerts at Read & Write, and Organization at Read; deleting a key
or a project needs Project at Admin. The token is in `provider.sops.env`, which `prepare.sh` exports as `SENTRY_AUTH_TOKEN`. Deleting the token,
or the integration, revokes it. The same file keeps the integration's client secret,
`SENTRY_CLIENT_SECRET`, which signs the webhooks Sentry sends; nothing uses it yet, and
`prepare.sh` never exports it.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/sentry/prepare.sh       # exports the token and backend credentials, decrypts inputs
tofu -chdir=tofu/sentry init -input=false -lockfile=readonly
tofu -chdir=tofu/sentry validate
tofu -chdir=tofu/sentry plan -input=false -detailed-exitcode
```

`prepare.sh` must be sourced, not executed, so its exports reach the shell that runs
`tofu`. It needs `sops`, `jq` and `git`. It decrypts `secrets.sops.yaml` into the ignored
`secrets.auto.tfvars.json`, which holds the state passphrase.

State and saved plans use enforced AES-GCM encryption. Never lose a passphrase. A new one rolls over in `state.tf`, under an `encrypted_metadata_alias` of its own, with the one before it as the fallback that reads older state.
State is remote, in the `homelab-tofu-state` bucket that `tofu/oracle` manages, under the key
`sentry/terraform.tfstate`, with S3-native locking. The backend's credentials come from
`tofu/shared/backend.sops.env`, which `prepare.sh` exports.

## Adoption

The team, the eight projects, their keys and the four alerts were imported into the remote
state, and the import blocks were removed after the adoption apply. Its one live change put
doppelganger and the three pheidippides projects, which had no team, in `regulad`, as the
provider requires a team on every project. The four code mappings and their repositories
were later imported the same way, changing nothing. matrix-synapse, which took upstream
Synapse's errors, was then deleted, as the organization keeps only its own projects. A
plan is now a no-op. Every adopted resource carries `prevent_destroy = true`.

## Not managed here

| What | Why, or who owns it |
|---|---|
| The organization `nefum` | Retired, and queued for deletion |
| The `homelab-tofu` integration and its token | This root's own credential, kept in `provider.sops.env` |
| Other custom integrations, such as Vercel's | The provider has no resource for custom integrations, as the FIXME in `versions.tf` says (#13); it only reads an installation, through `sentry_app_installation` |
| "Send a notification when pull requests are ready" | Sentry's default Seer alert; the provider cannot express its `seer_activity_trigger` |
| Dashboards | All 20 are Sentry's prebuilt dashboards |
| The organization's settings, such as requiring two-factor authentication | The provider's `sentry_organization` holds only an organization's name and slug, as the FIXME in `versions.tf` says (#13) |
| Data scrubbing, the organization's and each project's, IP addresses among it | The pinned provider has no resource for it; upstream support awaits a release, as the FIXME in `versions.tf` says (#12) |
| The GitHub integration, and its repositories no code mapping links to | Installed through GitHub; the integration is only read here |
| Members | Beyond an internal integration's permissions |

Discovery output stays local in `docs/snapshot/sentry/`. Every mutation or state change
needs Parker's explicit approval.
