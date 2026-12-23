# homelab

[![wakatime](https://wakatime.com/badge/github/regulad/homelab.svg)](https://wakatime.com/badge/github/regulad/homelab)

Declarative infrastructure for a home Proxmox cluster and an OCI tenancy:

1. Ansible for configuring hardware hosts (network appliances, hypervisors, macOS hosts)
2. OpenTofu for creating resources on hypervisors and cloud providers
3. Ansible again for configuring the remaining containerized/virtualized hosts that can't use something like cloud-init to be configured at provisionment-time.

WIP: the OpenTofu work is done but the writing of configuration for individual hosts and the Ansible plays to push said configuration is still a work in progress.

Everything here runs on Unix-like systems only: Linux (including WSL) or macOS,
with a POSIX shell. Native Windows is not supported.

Sensitive input values are encrypted with SOPS and age. State is encrypted
client-side and stored in a versioned OCI Object Storage bucket; state, plaintext
inputs, plans, and discovery snapshots are excluded from version history.

## Checks

[`.pre-commit-config.yaml`](.pre-commit-config.yaml) runs file-hygiene checks from the
pinned `pre-commit-hooks`, `tofu fmt`, `tofu validate`, TFLint, and public-repository
privacy guards: SOPS files must be encrypted, and neither OCIDs (other than named
stock images and Oracle-defined backup policies) nor GUA IPv6 literals may appear
in plaintext. The OpenTofu hooks use
the operator's installed OpenTofu and TFLint; pre-commit 4.4.0 or newer builds an
environment only for `pre-commit-hooks`. Initialize each root once
(`tofu -chdir=tofu/oracle init -input=false -lockfile=readonly`, after
`. tofu/oracle/prepare.sh` exports the backend credentials),
enable the Git hook with `pre-commit install`, and check everything with
`pre-commit run --all-files`.

See [`AGENTS.md`](AGENTS.md) for the repository's goal and the rules and
conventions agents follow; open work is in the GitHub issues.

Licensed under [GNU AGPLv3](LICENSE.md).

## Adjacent IaC projects

Tailnet ACL policy and DNS live in
[`regulad/tailscale-acls`](https://github.com/regulad/tailscale-acls).

Workstation configuration is at [`regulad/dotfiles`](https://github.com/regulad/dotfiles).

## LLM usage

<!--AI_USAGE_DISCLOSED-->
Anthropic's Claude Code using the models Claude Opus 5.5 and Claude Sonnet 5.6 and OpenAI's Codex using the models Claude Fable 5, Claude Opus 5, Claude Opus 5.5, Claude Sonnet 5, and Claude Sonnet 5.5 were used to accelerate the iteration of this project.
