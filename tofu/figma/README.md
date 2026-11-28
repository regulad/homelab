# figma (Figma)

Not an OpenTofu root: only the personal access tokens of the Figma account `regulad` live here,
in `secrets.sops.yaml`, as Docker Hub's live in `tofu/dockerhub`. The homelab uses Figma, but
Figma's own provider, [figma/terraform-provider-figma](https://github.com/figma/terraform-provider-figma),
manages nothing in Figma, so there is no reason to add it. Checked against its source on
2026-11-28, at its last release, v0.0.3 of 2023-10-05:

- it takes no configuration, so it holds no token and never calls Figma's API;
- its one resource, `figma_prevent_destroy`, keeps a random ID in state and fails its own destroy
  unless `TF_PREVENT_DESTROY=false` is set, a guard OpenTofu's own
  `lifecycle { prevent_destroy = true }` already gives every resource here.

## Personal access tokens

Each token is issued by hand in Figma's settings, under Security, under its name there,
`terraform-<user>--figma`, with only the scopes its user's endpoints require, and kept in
`figma_pats`; the comment above each gives its scopes. Figma shows a token once. A personal access token lasts 90 days at most, and
Figma's API cannot report when one expires; plan access tokens, which last up to a year, need an
Organization or Enterprise plan.

| Token | Scopes | Used by |
|---|---|---|
| `terraform-brand--figma` | `file_content:read` | regulad/brand's `Export from Figma` workflow, as its `FIGMA_TOKEN` Actions secret (`tofu/github`'s `repo-1475998679.tf`), for `GET /v1/files/:key` and `GET /v1/images/:key` |

To rotate one, issue a new token under the same name, put it in `secrets.sops.yaml` with
`sops edit`, deliver it as its user says, and then revoke the old one: for an Actions secret, an
apply of `tofu/github`'s workspace for that repository's account.
