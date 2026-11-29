# vercel (Vercel)

The `.tf` files are the source of truth for the projects of the Vercel team `regulad`
(slug `regulad0`, `team_JrB4YMLbrdINYpJ5RdhGyK3d`), the account's only team: each
project, its custom domains and its environment variables.

| Project | Repository | Custom domains | Environment |
|---|---|---|---|
| `battleship-visualizer` | `regulad/battleship-visualizer` | | |
| `github-readme-stats` | None: [GitHub Stats Extended](#github-readme-stats)'s image | | `PAT_1`, `WHITELIST` |
| `landing` | `regulad/landing` | `regulad.net` | `NEXT_PUBLIC_GA_TAG`, `NEXT_PUBLIC_SENTRY_DSN`, `NODE_OPTIONS`, `SENTRY_AUTH_TOKEN` |
| `ml4webedit` | `regulad/ml4webedit` | | `SENTRY_AUTH_TOKEN`, `VITE_SENTRY_DSN` |
| `picture-triangulator` | `regulad/picture-triangulator` | | |

| Location | Configuration |
|---|---|
| `project-<name>.tf` | One file per project: the project, then its custom domains, its environment variables, and the deployment of a project with no repository |
| `files/<project>/` | The files such a deployment uploads, byte for byte |
| `providers.tf`, `versions.tf` | Provider auth, the default team and the pinned version |
| `state.tf` | Enforced state encryption |
| `variables.tf` | The state passphrase, the GitHub personal access tokens, the Sentry organization tokens, and `tofu/ga4`'s and `tofu/sentry`'s state passphrases |
| `ga4.tf` | `tofu/ga4`'s outputs, read from its state: the properties' measurement IDs |
| `sentry.tf` | `tofu/sentry`'s outputs, read from its state: the projects' DSNs |
| `outputs.tf` | `recommended_ipv4s`: the IPv4 addresses Vercel recommends for each apex domain, which `tofu/cloudflare` writes as its A records |
| `moved.tf` | Every past address move, so old states and backups still plan cleanly |

## Provider

`vercel/vercel` comes from OpenTofu's registry, which holds no GPG key for it, so
`tofu init` skips its signature check; the checksums in `.terraform.lock.hcl`, for Linux and
macOS on amd64 and arm64, are what pin it.

## Projects

Every project is adopted as Vercel shows it; the first pass describes and later changes
prescribe. Each project's `<name>.vercel.app` domain, which Vercel assigns itself, is not
declared. The custom domains' DNS records, such as `_vercel` verification records, are
`tofu/cloudflare`'s.

### github-readme-stats

The project runs [GitHub Stats Extended](https://github.com/stats-organization/github-stats-extended),
the maintained successor of anuraghazra/github-readme-stats, from the image upstream publishes,
with no repository of its own. `vercel_deployment` uploads `files/github-readme-stats/Dockerfile`,
a single `FROM` that pins a release by its digest, and Vercel's Container runtime builds and runs
it. regulad/regulad's README embeds its cards from the project's production domain,
`github-readme-stats-five-mocha-74.vercel.app`.

A new release is pinned by the shared `maintenance.yml`'s `github-stats-extended` play, run from
either stage on the controller alone, and then committed and applied:

```bash
cd ansible-hardware && ansible-playbook playbooks/maintenance.yml --tags github-stats-extended --skip-tags always
```

A deployment is immutable, so a new release, a change to that `FROM` line, plans as a replacement
of the deployment, and so does a change to `PAT_1` or `WHITELIST`, which reaches only deployments
built after it. Vercel keeps each deployment replaced. The provider waits for the new one's build,
and a build that fails fails the apply and leaves production on the one before.

## Environment variables

Values come from SOPS, and sensitive ones are declared `sensitive`, as Vercel then never
returns them. A GitHub personal access token is not written here: `prepare.sh` reads the
`pat` and `fine_grained` maps from `tofu/github-user/personal.sops.yaml`, its only copy, as
`github_pats`, so a token
this root and `tofu/github` both use is rotated in one place and applied in each. A Sentry
organization token likewise comes from `tofu/sentry/org-tokens.sops.yaml`, its only copy, as
`sentry_auth_tokens`: ml4webedit's production build makes its Sentry release and uploads its
source maps with `terraform-ml4webedit`, and landing's with `terraform-parkerwahle`, which keeps its
repository's earlier name.

## Credentials

OpenTofu authenticates with a Vercel access token for the `regulad` team, made in the
account's token settings (https://vercel.com/account/tokens). It is in
`provider.sops.env`, which `prepare.sh` exports as `VERCEL_API_TOKEN`. Deleting the token
revokes it.

## Running it

From the repository root, in bash or zsh on Linux or macOS:

```bash
. tofu/vercel/prepare.sh       # exports the token and backend credentials, decrypts inputs
tofu -chdir=tofu/vercel init -input=false -lockfile=readonly
tofu -chdir=tofu/vercel validate
tofu -chdir=tofu/vercel plan -input=false -detailed-exitcode
```
