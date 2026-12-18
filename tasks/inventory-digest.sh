#!/bin/sh
# Print a digest of what one terraform_state inventory source selects from its
# root's state: the plugin's own cache entry, the resources whose attributes
# become host variables. The cache is made for this digest alone, in a private
# temporary directory removed after it, as it holds those attributes in
# plaintext; the operator's cache is left as it is.
#
#   tasks/inventory-digest.sh [--into <directory>] <stage>/inventory/<root>.terraform_state.yml
#
# With --into, it prints nothing, and leaves the selection in
# <directory>/cache and the source's `ansible-inventory --graph` in
# <directory>/graph instead, for tasks/dependents.py, which made the directory
# and removes it.
set -eu
into=
if [ "$1" = --into ]; then
    into=$2
    shift 2
fi
source=$1
stage=${source%%/*}
top=$(git rev-parse --show-toplevel)
. "$top/tasks/alock-path.sh"
if [ -n "$into" ]; then
    cache=$into/cache
    graph=$into/graph
    mkdir "$cache"
else
    cache=$(mktemp -d)
    graph=/dev/null
    trap 'rm -rf "$cache"' EXIT
fi
(
    cd "$top/$stage"
    ANSIBLE_INVENTORY_CACHE_CONNECTION=$cache PATH="$PWD/bin:$PATH" \
        sops exec-env ../tofu/shared/backend.sops.env \
        "ansible-inventory -i '${source#*/}' --graph --flush-cache"
) >"$graph"
[ -n "$into" ] || find "$cache" -type f -exec cat {} + | cksum
