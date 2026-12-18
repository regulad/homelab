# shellcheck shell=sh
# Prepare the calling shell to run OpenTofu in tofu/searchconsole: export the
# state backend's credentials, and decrypt the OpenTofu inputs, this root's
# state passphrase and tofu/gcp's and tofu/cloudflare's, into the gitignored
# secrets.auto.tfvars.json file.
#
# Source it from anywhere in the clone; do not execute it:
#
#   . tofu/searchconsole/prepare.sh
#
# The resource definitions are ordinary .tf files. This script only decrypts
# values; it never generates HCL, calls Google or Cloudflare, imports state, or
# applies infrastructure changes. The backend's credentials stay in the
# environment, never on disk; providers.tf assembles tofu-searchconsole's key
# file from tofu/gcp's tofu_searchconsole output, and takes its Cloudflare
# token from tofu/cloudflare's dns_tokens output. It works in sh, bash and zsh,
# and reports failure through its exit status instead of exiting the shell.

_homelab_sops() {
    # sops looks in ~/.config only on Linux; use the same identity on macOS.
    if [ -z "${SOPS_AGE_KEY_FILE-}${SOPS_AGE_KEY-}${SOPS_AGE_KEY_CMD-}" ] &&
        [ -f "$HOME/.config/sops/age/keys.txt" ]; then
        SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt" sops "$@"
    else
        sops "$@"
    fi
}

_homelab_searchconsole_prepare() {
    # dash, bash, zsh and macOS sh all support local.
    # shellcheck disable=SC3043
    local root dir destination plaintext backend name value gcp gcp_previous cloudflare cloudflare_previous
    root=$(git rev-parse --show-toplevel) || return 1
    dir="$root/tofu/searchconsole"
    destination="$dir/secrets.auto.tfvars.json"
    if ! git -C "$dir" check-ignore -q -- "$destination"; then
        echo 'prepare.sh: decrypted inputs must be gitignored.' >&2
        return 1
    fi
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
    if ! printf '%s\n' "$plaintext" |
        jq -e '(keys == ["state_encryption_passphrase"]) and (.state_encryption_passphrase != "")' >/dev/null; then
        echo 'prepare.sh: unexpected searchconsole input file: expected only the state passphrase input.' >&2
        return 1
    fi
    # tofu/gcp's state passphrase, which gcp.tf needs to read its outputs, joins
    # the inputs from tofu/gcp's own encrypted file, its only copy. Every
    # passphrase passes through pipes, never a command line.
    gcp=$(_homelab_sops decrypt --extract '["state_encryption_passphrase"]' "$root/tofu/gcp/secrets.sops.yaml") || return 1
    # Its previous passphrase, for its state until its own apply writes it
    # again (state.tf's fallback).
    gcp_previous=$(_homelab_sops decrypt --extract '["previous_state_encryption_passphrase"]' "$root/tofu/gcp/secrets.sops.yaml") || return 1
    if [ -z "$gcp" ]; then
        echo 'prepare.sh: tofu/gcp/secrets.sops.yaml has no state_encryption_passphrase.' >&2
        return 1
    fi
    # tofu/cloudflare's, which cloudflare.tf needs, likewise, from tofu/cloudflare's
    # own.
    cloudflare=$(_homelab_sops decrypt --extract '["state_encryption_passphrase"]' "$root/tofu/cloudflare/secrets.sops.yaml") || return 1
    # Its previous passphrase, for its state until its own apply writes it
    # again (state.tf's fallback).
    cloudflare_previous=$(_homelab_sops decrypt --extract '["previous_state_encryption_passphrase"]' "$root/tofu/cloudflare/secrets.sops.yaml") || return 1
    if [ -z "$cloudflare" ]; then
        echo 'prepare.sh: tofu/cloudflare/secrets.sops.yaml has no state_encryption_passphrase.' >&2
        return 1
    fi
    plaintext=$({
        printf '%s\n' "$plaintext"
        printf '%s' "$gcp" | jq -R -s '{gcp_state_encryption_passphrase: .}'
        printf '%s' "$gcp_previous" | jq -R -s '{gcp_previous_state_encryption_passphrase: .}'
        printf '%s' "$cloudflare" | jq -R -s '{cloudflare_state_encryption_passphrase: .}'
        printf '%s' "$cloudflare_previous" | jq -R -s '{cloudflare_previous_state_encryption_passphrase: .}'
    } | jq -s add) || return 1
    if [ -e "$destination" ] && [ -z "${HOMELAB_REPLACE_INPUTS-}" ]; then
        # Compare data, not formatting. Preserve any differing local edits.
        if [ "$(jq -S -c . "$destination")" != "$(printf '%s\n' "$plaintext" | jq -S -c .)" ]; then
            echo 'prepare.sh: secrets.auto.tfvars.json has local edits. Preserve them before decrypting updated inputs.' >&2
            return 1
        fi
    else
        # Written beside it, readable by its owner alone (mktemp), and renamed
        # into place, so that a reader never finds it missing or half written,
        # as when tasks/tofu.sh replaces it (HOMELAB_REPLACE_INPUTS).
        (
            temporary=$(mktemp "$destination.XXXXXX") || exit 1
            if printf '%s\n' "$plaintext" >"$temporary" && mv -f "$temporary" "$destination"; then
                exit 0
            fi
            rm -f "$temporary"
            exit 1
        ) || return 1
    fi
    for name in AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_ENDPOINT_URL_S3; do
        value=$(printf '%s\n' "$backend" | sed -n "s/^$name=//p" | head -n 1)
        export "$name=$value"
    done
    echo 'Loaded the state backend credentials for this shell. Decrypted inputs are ready.'
}

_homelab_searchconsole_prepare
_homelab_status=$?
unset -f _homelab_searchconsole_prepare _homelab_sops
# eval expands the status before unsetting it, so the subshell's exit status is
# the last one and becomes the status of sourcing this file.
eval "unset _homelab_status; (exit $_homelab_status)"
