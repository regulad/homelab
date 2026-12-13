# shellcheck shell=sh
# Prepare the calling shell to run OpenTofu in tofu/github: export the selected
# workspace's GitHub App private key and the state backend's credentials, and
# decrypt the OpenTofu inputs, with regulad's and regubot's personal access
# tokens from tofu/github-user's personal.sops.yaml and bot.sops.yaml, the
# Sentry organization tokens from tofu/sentry's org-tokens.sops.yaml, the Figma
# personal access tokens from tofu/figma's secrets.sops.yaml, their only
# copies, and tofu/tailscale's state passphrase, into the gitignored
# secrets.auto.tfvars.json file.
#
# Source it from anywhere in the clone; do not execute it. Source it again
# after selecting another workspace, for that workspace's key:
#
#   . tofu/github/prepare.sh
#
# The resource definitions are ordinary .tf files. This script only decrypts
# values; it never generates HCL, calls GitHub, imports state, or applies
# infrastructure changes. The credentials stay in the environment, never on disk.
# It works in sh, bash and zsh, and reports failure through its exit status
# instead of exiting the shell.

_homelab_sops() {
    # sops looks in ~/.config only on Linux; use the same identity on macOS.
    if [ -z "${SOPS_AGE_KEY_FILE-}${SOPS_AGE_KEY-}${SOPS_AGE_KEY_CMD-}" ] &&
        [ -f "$HOME/.config/sops/age/keys.txt" ]; then
        SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt" sops "$@"
    else
        sops "$@"
    fi
}

_homelab_github_prepare() {
    # dash, bash, zsh and macOS sh all support local.
    # shellcheck disable=SC3043
    local root dir destination plaintext pats bot_pats sentry figma tailscale azure provider backend name value workspace tailscale_previous azure_previous sentry_state sentry_state_previous
    root=$(git rev-parse --show-toplevel) || return 1
    dir="$root/tofu/github"
    destination="$dir/secrets.auto.tfvars.json"
    if ! git -C "$dir" check-ignore -q -- "$destination"; then
        echo 'prepare.sh: decrypted inputs must be gitignored.' >&2
        return 1
    fi
    # Provider credentials: each workspace's App key,
    # GITHUB_APP_<WORKSPACE>_PEM_FILE, and nothing else, each present. Values
    # are never printed.
    provider=$(_homelab_sops decrypt "$dir/provider.sops.env") || return 1
    name=$(printf '%s\n' "$provider" | grep -v -E '^[[:space:]]*(#|$)' |
        grep -v -E '^GITHUB_APP_(PERSONAL|BOT)_PEM_FILE=' | head -n 1 | cut -d= -f1)
    if [ -n "$name" ]; then
        echo "prepare.sh: unexpected key in provider.sops.env: $name" >&2
        return 1
    fi
    for name in GITHUB_APP_PERSONAL_PEM_FILE GITHUB_APP_BOT_PEM_FILE; do
        if ! printf '%s\n' "$provider" | grep -q "^$name=."; then
            echo "prepare.sh: provider.sops.env is missing $name." >&2
            return 1
        fi
    done
    # The s3 backend reads these from the environment, so they never reach
    # .terraform/ or saved plans. Check every name before exporting any.
    backend=$(_homelab_sops decrypt "$root/tofu/shared/backend.sops.env") || return 1
    for name in AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_ENDPOINT_URL_S3; do
        if ! printf '%s\n' "$backend" | grep -q "^$name=."; then
            echo "prepare.sh: tofu/shared/backend.sops.env is missing $name." >&2
            return 1
        fi
    done
    plaintext=$(_homelab_sops decrypt --output-type json "$dir/secrets.sops.yaml") || return 1
    # regulad's personal access tokens, classic under pat and fine-grained
    # under fine_grained, by their names on GitHub, from their only copy,
    # tofu/github-user's personal.sops.yaml.
    pats=$(_homelab_sops decrypt --output-type json \
        "$root/tofu/github-user/personal.sops.yaml") || return 1
    # regubot's, likewise, from bot.sops.yaml.
    bot_pats=$(_homelab_sops decrypt --output-type json \
        "$root/tofu/github-user/bot.sops.yaml") || return 1
    # The Sentry organization tokens, by repository, from their only copy,
    # tofu/sentry's org-tokens.sops.yaml.
    sentry=$(_homelab_sops decrypt --extract '["org_tokens"]' --output-type json \
        "$root/tofu/sentry/org-tokens.sops.yaml") || return 1
    # The Figma personal access tokens, by their names in Figma, from their
    # only copy, tofu/figma's secrets.sops.yaml.
    figma=$(_homelab_sops decrypt --extract '["figma_pats"]' --output-type json \
        "$root/tofu/figma/secrets.sops.yaml") || return 1
    plaintext=$({
        printf '%s\n' "$plaintext"
        printf '%s' "$pats" | jq '{github_pats: {pat, fine_grained}}'
        printf '%s' "$bot_pats" | jq '{bot_github_pats: {pat, fine_grained}}'
        printf '%s' "$sentry" | jq '{sentry_auth_tokens: .}'
        printf '%s' "$figma" | jq '{figma_pats: .}'
    } | jq -s add) || return 1
    # An empty value is a slot scaffolded for a secret not yet issued
    # (AGENTS.md, Secrets to add by hand): it is left out of the input, so a
    # resource that reads it fails the plan on a missing key instead of
    # blanking a repository's secret, and every other resource still plans.
    plaintext=$(printf '%s\n' "$plaintext" | jq 'walk(if type == "object" then with_entries(select(.value != "")) else . end)') || return 1
    # tofu/tailscale's state passphrase, which tailscale.tf needs to read its
    # outputs, from tofu/tailscale's own encrypted file, its only copy.
    tailscale=$(_homelab_sops decrypt --extract '["state_encryption_passphrase"]' "$root/tofu/tailscale/secrets.sops.yaml") || return 1
    # Its previous passphrase, for its state until its own apply writes it
    # again (state.tf's fallback).
    tailscale_previous=$(_homelab_sops decrypt --extract '["previous_state_encryption_passphrase"]' "$root/tofu/tailscale/secrets.sops.yaml") || return 1
    if [ -z "$tailscale" ]; then
        echo 'prepare.sh: tofu/tailscale/secrets.sops.yaml has no state_encryption_passphrase.' >&2
        return 1
    fi
    # tofu/azure's, likewise, for azure.tf.
    azure=$(_homelab_sops decrypt --extract '["state_encryption_passphrase"]' "$root/tofu/azure/secrets.sops.yaml") || return 1
    # Its previous passphrase, for its state until its own apply writes it
    # again (state.tf's fallback).
    azure_previous=$(_homelab_sops decrypt --extract '["previous_state_encryption_passphrase"]' "$root/tofu/azure/secrets.sops.yaml") || return 1
    if [ -z "$azure" ]; then
        echo 'prepare.sh: tofu/azure/secrets.sops.yaml has no state_encryption_passphrase.' >&2
        return 1
    fi
    # tofu/sentry's, likewise, for sentry.tf.
    sentry_state=$(_homelab_sops decrypt --extract '["state_encryption_passphrase"]' "$root/tofu/sentry/secrets.sops.yaml") || return 1
    # Its previous passphrase, for its state until its own apply writes it
    # again (state.tf's fallback).
    sentry_state_previous=$(_homelab_sops decrypt --extract '["previous_state_encryption_passphrase"]' "$root/tofu/sentry/secrets.sops.yaml") || return 1
    if [ -z "$sentry_state" ]; then
        echo 'prepare.sh: tofu/sentry/secrets.sops.yaml has no state_encryption_passphrase.' >&2
        return 1
    fi
    plaintext=$({
        printf '%s\n' "$plaintext"
        printf '%s' "$tailscale" | jq -R -s '{tailscale_state_encryption_passphrase: .}'
        printf '%s' "$tailscale_previous" | jq -R -s '{tailscale_previous_state_encryption_passphrase: .}'
        printf '%s' "$azure" | jq -R -s '{azure_state_encryption_passphrase: .}'
        printf '%s' "$azure_previous" | jq -R -s '{azure_previous_state_encryption_passphrase: .}'
        printf '%s' "$sentry_state" | jq -R -s '{sentry_state_encryption_passphrase: .}'
        printf '%s' "$sentry_state_previous" | jq -R -s '{sentry_previous_state_encryption_passphrase: .}'
    } | jq -s add) || return 1
    if [ -e "$destination" ]; then
        # Compare data, not formatting. Preserve any differing local edits.
        if [ "$(jq -S -c . "$destination")" != "$(printf '%s\n' "$plaintext" | jq -S -c .)" ]; then
            echo 'prepare.sh: secrets.auto.tfvars.json has local edits. Preserve them before decrypting updated inputs.' >&2
            return 1
        fi
    else
        (umask 077 && printf '%s\n' "$plaintext" >"$destination") || return 1
    fi
    for name in AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_ENDPOINT_URL_S3; do
        value=$(printf '%s\n' "$backend" | sed -n "s/^$name=//p" | head -n 1)
        export "$name=$value"
    done
    # The selected workspace, TF_WORKSPACE's or the one .terraform records,
    # decides which account a plan touches, and so which App's key the provider
    # reads, as GITHUB_APP_PEM_FILE. The default workspace has none.
    workspace=${TF_WORKSPACE:-}
    if [ -z "$workspace" ]; then
        workspace=default
        if [ -f "$dir/.terraform/environment" ]; then
            workspace=$(cat "$dir/.terraform/environment")
        fi
    fi
    case $workspace in
    personal | bot)
        name="GITHUB_APP_$(printf '%s' "$workspace" | tr '[:lower:]' '[:upper:]')_PEM_FILE"
        value=$(printf '%s\n' "$provider" | sed -n "s/^$name=//p" | head -n 1)
        export "GITHUB_APP_PEM_FILE=$value"
        echo "Loaded the $workspace workspace's GitHub App key and the state backend credentials for this shell. Decrypted inputs are ready. Source this again after selecting another workspace."
        ;;
    *)
        unset GITHUB_APP_PEM_FILE
        echo "Loaded the state backend credentials for this shell. Decrypted inputs are ready. The selected workspace, $workspace, has no App: select personal or bot, then source this again."
        ;;
    esac
}

_homelab_github_prepare
_homelab_status=$?
unset -f _homelab_github_prepare _homelab_sops
# eval expands the status before unsetting it, so the subshell's exit status is
# the last one and becomes the status of sourcing this file.
eval "unset _homelab_status; (exit $_homelab_status)"
