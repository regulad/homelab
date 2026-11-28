# figma (Figma)

Not an OpenTofu root. The homelab uses Figma, but Figma's own provider,
[figma/terraform-provider-figma](https://github.com/figma/terraform-provider-figma), manages
nothing in Figma, so there is no reason to add it. Checked against its source on 2026-11-28, at its
last release, v0.0.3 of 2023-10-05:

- it takes no configuration, so it holds no token and never calls Figma's API;
- its one resource, `figma_prevent_destroy`, keeps a random ID in state and fails its own destroy
  unless `TF_PREVENT_DESTROY=false` is set, a guard OpenTofu's own
  `lifecycle { prevent_destroy = true }` already gives every resource here.

This folder is to hold the Figma account's secrets the homelab needs, in SOPS, as Docker Hub's
live in `tofu/dockerhub` and Google's in `tofu/google`. None is kept yet.
