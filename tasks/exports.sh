#!/bin/sh
# Export the SSH client configuration and host keys of both Ansible stages'
# exported groups, and svc-dotfiles's Jenkins credential, to regulad/dotfiles,
# which deploys them (its docs/homelab-exports.md). Each stage renders
# ansible-common/exports/'s templates from its own inventory, and the two are
# joined; the generated stage also renders ansible-generated/exports/'s. Each
# file is compared with the plaintext of its copy on dotfiles' master and, on
# apply, those that differ are age-encrypted to dotfiles' key and committed to
# its master in one commit as regubot, through GraphQL's createCommitOnBranch,
# which GitHub signs and which refuses a master that moved since it was read.
# AGENTS.md § Tasks.
#
#   tasks/exports.sh plan    exit 0: dotfiles has them; 2: they differ (shown,
#                            but for the secret one, which is only named)
#   tasks/exports.sh apply   commit them where they differ
set -eu
mode=$1
top=$(git rev-parse --show-toplevel)
# regulad/dotfiles, by its ID, which a rename keeps; and its paths, under the
# source state's home/ (dotfiles' .chezmoiroot). chezmoi decrypts and encrypts
# them with the age settings dotfiles' home/.chezmoi.toml.tmpl gives this
# machine: its recipient, its identity and the age command it runs.
repository=1114033008
config_path=home/dot_ssh/config.d/encrypted_private_98-homelab.age
hosts_path=home/dot_ssh/known_hosts.d/encrypted_private_homelab.age
# svc-dotfiles's username and API token for Jenkins, as JSON, which dotfiles'
# templates read with include ... | decrypt, as they read its Nexus credential.
jenkins_path=home/.chezmoitemplates/secrets/jenkins-svc-dotfiles.json.age
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# One template, rendered from a stage's inventory on the controller alone by an
# ad hoc run against localhost: no host is contacted, and alock wraps only
# ansible-playbook. The generated stage's inventory reads OpenTofu state, and
# its lookups of tofu/gonkputer's outputs need that root's prepare.sh run once.
render_file() {
    stage=$1 src=$2 dest=$3
    if ! (cd "$top/$stage" && sops exec-env ../tofu/shared/backend.sops.env \
        "PATH=\"\$PWD/bin:\$PATH\" ANSIBLE_DEPRECATION_WARNINGS=0 ansible localhost -o -e exports_known_hosts=$top/$stage/known_hosts -m ansible.builtin.template -a 'src=$src dest=$dest mode=0600'") \
        >"$dest.log" 2>&1; then
        cat "$dest.log" >&2
        exit 1
    fi
}
# One stage's two SSH files.
render() {
    for file in ssh_config known_hosts; do
        render_file "$1" "../ansible-common/exports/$file.j2" "$work/$1.$file"
    done
}
render ansible-hardware
render ansible-generated
render_file ansible-generated exports/jenkins.json.j2 "$work/jenkins.json"
{
    echo "# regulad/homelab's hosts, generated from its inventories: edit them there."
    cat "$work/ansible-hardware.ssh_config" "$work/ansible-generated.ssh_config"
} >"$work/ssh_config"
cat "$work/ansible-hardware.known_hosts" "$work/ansible-generated.known_hosts" >"$work/known_hosts"

# What dotfiles' master holds, decrypted; nothing where a file is absent.
api=https://api.github.com/repositories/$repository
fetch() {
    status=$(curl -sS -o "$work/$2.age" -w '%{http_code}' -H 'Accept: application/vnd.github.raw+json' "$api/contents/$1?ref=master")
    case $status in
    200) chezmoi decrypt "$work/$2.age" >"$work/$2.current" ;;
    404) : >"$work/$2.current" ;;
    *) echo "exports: GitHub answered $status for $1" >&2; exit 1 ;;
    esac
}
fetch "$config_path" ssh_config
fetch "$hosts_path" known_hosts
fetch "$jenkins_path" jenkins.json

# Each file's path in dotfiles.
path_of() {
    case $1 in
    ssh_config) echo "$config_path" ;;
    known_hosts) echo "$hosts_path" ;;
    jenkins.json) echo "$jenkins_path" ;;
    esac
}

# The files that differ; the secret one is named, never shown.
changed=
for file in ssh_config known_hosts jenkins.json; do
    if ! cmp -s "$work/$file.current" "$work/$file"; then
        changed="$changed $file"
        case $file in
        jenkins.json) echo "exports: dotfiles/$file differs from homelab's; it holds a token, so it is not shown." ;;
        *) diff -u --label "dotfiles/$file" --label "homelab/$file" "$work/$file.current" "$work/$file" || true ;;
        esac
    fi
done
if [ -z "$changed" ]; then
    echo "exports: dotfiles' master has every file as homelab renders it."
    exit 0
fi
[ "$mode" = apply ] || exit 2

# Encrypted afresh, as age output differs on every run; chezmoi armors it, so
# the commit is text.
for file in $changed; do
    chezmoi encrypt "$work/$file" >"$work/$file.new.age"
    jq -n --arg path "$(path_of "$file")" --arg contents "$(base64 -w 0 "$work/$file.new.age")" \
        '{path: $path, contents: $contents}'
done | jq -s . >"$work/additions.json"
subjects=
case " $changed " in *" ssh_config "* | *" known_hosts "*) subjects="ssh: homelab's hosts" ;; esac
case " $changed " in *" jenkins.json "*) subjects="${subjects:+$subjects; }jenkins: svc-dotfiles's API token" ;; esac

# The token is regubot's terraform-exports--dotfiles, read into this process
# alone and handed to curl on its stdin.
token=$(sops decrypt --extract '["pat"]["terraform-exports--dotfiles"]' "$top/tofu/github-user/bot.sops.yaml")
if [ -z "$token" ]; then
    echo "exports: tofu/github-user/bot.sops.yaml's pat.terraform-exports--dotfiles is empty: fill it with sops edit." >&2
    exit 1
fi
name=$(curl -fsS "$api" | jq -r .full_name)
jq -n --arg owner "${name%/*}" --arg name "${name#*/}" \
    '{query: "query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { ref(qualifiedName: \"refs/heads/master\") { target { oid } } } }", variables: {owner: $owner, name: $name}}' >"$work/head.json"
head=$(printf 'header = "Authorization: bearer %s"\n' "$token" |
    curl -sS --config - -X POST -H 'Content-Type: application/json' --data-binary "@$work/head.json" https://api.github.com/graphql |
    jq -r '.data.repository.ref.target.oid')
commit=$(git -C "$top" rev-parse --short=12 HEAD)
jq -n --arg repo "$name" --arg head "$head" \
    --arg headline "[no ci] $subjects, from regulad/homelab@$commit" \
    --slurpfile additions "$work/additions.json" \
    '{query: "mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid url } } }",
      variables: {input: {branch: {repositoryNameWithOwner: $repo, branchName: "master"}, expectedHeadOid: $head,
        message: {headline: $headline},
        fileChanges: {additions: $additions[0]}}}}' >"$work/commit.json"
result=$(printf 'header = "Authorization: bearer %s"\n' "$token" |
    curl -sS --config - -X POST -H 'Content-Type: application/json' --data-binary "@$work/commit.json" https://api.github.com/graphql)
unset token
url=$(printf '%s' "$result" | jq -r '.data.createCommitOnBranch.commit.url // empty')
if [ -z "$url" ]; then
    printf '%s\n' "$result" | jq -c '.errors' >&2
    exit 1
fi
echo "exports: committed $url"
