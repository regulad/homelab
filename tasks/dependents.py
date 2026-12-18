#!/usr/bin/env python3
"""The tasks that propagate an apply to the steps that read what it changed.

AGENTS.md § Tasks is the manual. Two uses:

    tasks/dependents.py snapshot <step>
        Print, as JSON, digests of what an OpenTofu step exposes: each of its
        outputs, each entry of an output that is a map, and, for every
        inventory source that reads the step's root, each host's attributes
        and each group's members. Values are only ever digests, and a map
        output's keys are digested too; the names of outputs, attributes,
        hosts and groups are kept as they are. tasks/tofu.yml's apply writes
        one to .task/before/<step> before it applies.

    tasks/dependents.py <step> [--before <snapshot>]
        Print the tasks that propagate the step's apply, one `<task>
        [VAR=value]` a line, from each step's `references`. With the snapshot
        from before the apply, compared with the same digests taken after it,
        only what the apply changed propagates:
        - an OpenTofu step, or the export, is planned when an output it reads
          changed, or a host or group of an inventory source it reads;
        - an Ansible step is checked on the hosts that read what changed: each
          host whose own entry in an inventory source changed, the hosts whose
          entries changed in a map output they look up by their own name
          (`[inventory_hostname]`), and, limited by where the file is, each
          file that looks up an output that changed some other way, or reads a
          host or group that changed through `hostvars[...]` or `groups[...]`.
          A file in host_vars limits the check to its host, one in group_vars
          to its group; anywhere else, such as a role, a playbook or
          group_vars/all, the whole step is planned.
        Without a snapshot, as after an Ansible step's apply, or an OpenTofu
        one whose snapshot failed, each step that reads the applied one
        propagates as if all of it changed, limited by where the files that
        read it are.

Reads STEPS, the pipeline's steps, and TASK, go-task's executable. Runs on the
standard library alone, under Python 3.9 or later: tests/test_dependents.py.
"""

import collections
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

TOP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# --- Digests -------------------------------------------------------------------


def digest(value):
    """A value's digest: SHA-256 of its JSON, with keys sorted."""
    text = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(text.encode()).hexdigest()


def key_digest(key):
    """A map output's key as the snapshot on disk keeps it."""
    return hashlib.sha256(key.encode()).hexdigest()


def run(argv):
    """A command's standard output; its standard error passes through."""
    return subprocess.run(argv, cwd=TOP, stdout=subprocess.PIPE, check=True, text=True).stdout


def read(path):
    with open(os.path.join(TOP, path), encoding="utf-8", errors="replace") as handle:
        return handle.read()


# --- Outputs -------------------------------------------------------------------


def output_digests(outputs):
    """Each output's digest from `tofu output -json`, and those of a map's
    entries, by their keys as they are: to_snapshot() digests the keys."""
    result = {}
    for name, output in outputs.items():
        value = output.get("value") if isinstance(output, dict) else output
        entry = {"value": digest(value)}
        if isinstance(value, dict):
            entry["keys"] = {key: digest(item) for key, item in value.items()}
        result[name] = entry
    return result


def step_outputs(step):
    root, _, workspace = step.partition(".")
    argv = ["tasks/tofu.sh", root] + ([workspace] if workspace else []) + ["--", "output", "-json"]
    return output_digests(json.loads(run(argv) or "{}"))


# --- Inventory -----------------------------------------------------------------


def state_key(root):
    return re.compile(r'key: *"?' + re.escape(root) + r'/terraform\.tfstate')


def inventory_sources(root):
    """The terraform_state inventory sources, from the repository's top, that
    read the root's state."""
    found = []
    for stage in sorted(os.listdir(TOP)):
        directory = stage + "/inventory"
        if not stage.startswith("ansible-") or not os.path.isdir(os.path.join(TOP, directory)):
            continue
        for name in sorted(os.listdir(os.path.join(TOP, directory))):
            source = directory + "/" + name
            if name.endswith(".terraform_state.yml") and state_key(root).search(read(source)):
                found.append(source)
    return found


def hostname_attribute(text):
    """The attribute an inventory source names its hosts by: its first
    `hostnames` entry."""
    match = re.search(r"^hostnames:\s*\n\s*-\s*['\"]?([A-Za-z_]\w*)", text, re.MULTILINE)
    return match.group(1) if match else "name"


def compose_keys(text):
    """The variables an inventory source composes from its hosts' attributes:
    a read of one may follow any attribute."""
    keys, inside = [], False
    for line in text.splitlines():
        if re.match(r"compose:\s*$", line):
            inside = True
        elif inside and re.match(r"[A-Za-z_]", line):
            break
        elif inside:
            match = re.match(r"  ([A-Za-z_]\w*):", line)
            if match:
                keys.append(match.group(1))
    return keys


def host_attributes(resources, hostname):
    """Each host's attributes' digests, from the resources the plugin selects.
    An ansible_host's variables, which state keeps as {type, value}, count as
    attributes of their own, as they become host variables."""
    hosts = {}
    for resource in resources:
        for instance in resource.get("instances") or []:
            attributes = dict(instance.get("attributes") or {})
            name = attributes.get(hostname)
            if not isinstance(name, str):
                continue
            flat = {}
            variables = attributes.pop("variables", None)
            if isinstance(variables, dict) and isinstance(variables.get("value"), dict):
                flat.update(variables["value"])
            elif variables is not None:
                flat["variables"] = variables
            for key, value in attributes.items():
                flat.setdefault(key, value)
            hosts[name] = {key: digest(value) for key, value in flat.items()}
    return hosts


def graph_groups(text):
    """Each group's members, its child groups' included, from
    `ansible-inventory --graph`, which indents each level by three columns."""
    members, stack = {}, []
    for line in text.splitlines():
        if not line.strip():
            continue
        at = line.find("|--")
        depth, item = (at // 3 + 1, line[at + 3:].strip()) if at >= 0 else (0, line.strip())
        del stack[depth:]
        if item.startswith("@") and item.endswith(":"):
            stack.append(item[1:-1])
            members.setdefault(item[1:-1], set())
        else:
            for group in stack:
                members[group].add(item)
    return {group: sorted(hosts) for group, hosts in members.items()}


def cache_payload(path):
    """The resources an inventory cache file holds: ansible-core's jsonfile
    cache keeps the value as a JSON string under __payload__."""
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    if isinstance(data, dict) and isinstance(data.get("__payload__"), str):
        data = json.loads(data["__payload__"])
    return data if isinstance(data, list) else []


def inventory_state(source):
    """One source's hosts and groups, as the plugin selects them into a cache
    made for this read alone (tasks/inventory-digest.sh), removed after it, as
    it holds the attributes in plaintext."""
    directory = tempfile.mkdtemp()
    try:
        run(["tasks/inventory-digest.sh", "--into", directory, source])
        resources = []
        for parent, _, names in os.walk(os.path.join(directory, "cache")):
            for name in names:
                resources.extend(cache_payload(os.path.join(parent, name)))
        with open(os.path.join(directory, "graph"), encoding="utf-8") as handle:
            graph = handle.read()
    finally:
        shutil.rmtree(directory, ignore_errors=True)
    text = read(source)
    return {
        "hosts": host_attributes(resources, hostname_attribute(text)),
        "groups": graph_groups(graph),
        "compose": compose_keys(text),
    }


# --- Snapshots -----------------------------------------------------------------


def take_snapshot(step):
    return {
        "outputs": step_outputs(step),
        "inventory": {source: inventory_state(source) for source in inventory_sources(step.split(".")[0])},
    }


def to_snapshot(state):
    """A snapshot as it is written to disk: each map output's keys digested."""
    outputs = {}
    for name, entry in state["outputs"].items():
        outputs[name] = dict(entry)
        if "keys" in entry:
            outputs[name]["keys"] = {key_digest(key): value for key, value in entry["keys"].items()}
    return {"outputs": outputs, "inventory": state["inventory"]}


# --- What changed --------------------------------------------------------------


class Whole:
    """An output that changed as a whole, rather than in some of its entries."""

    def __repr__(self):
        return "ALL"


ALL = Whole()


def changed_outputs(before, after):
    """Each output that changed: ALL, or for a map whose entries changed, the
    keys of those changed or added. An entry removed leaves no host to check,
    so a map that only lost entries has no keys, but still counts as changed."""
    changed = {}
    for name in set(before) | set(after):
        old, new = before.get(name), after.get(name)
        if old is None or new is None:
            changed[name] = ALL
        elif old["value"] == new["value"]:
            continue
        elif "keys" in old and "keys" in new:
            changed[name] = {key for key, value in new["keys"].items() if old["keys"].get(key_digest(key)) != value}
        else:
            changed[name] = ALL
    return changed


EMPTY_SOURCE = {"hosts": {}, "groups": {}, "compose": []}


class InventoryChange:
    """What changed in one inventory source between two snapshots of it."""

    def __init__(self, before, after):
        old_hosts, new_hosts = before["hosts"], after["hosts"]
        self.hosts = set(new_hosts)
        self.added = self.hosts - set(old_hosts)
        self.removed = set(old_hosts) - self.hosts
        self.attributes = {}
        for host in set(old_hosts) & self.hosts:
            old, new = old_hosts[host], new_hosts[host]
            names = {name for name in set(old) | set(new) if old.get(name) != new.get(name)}
            if names:
                self.attributes[host] = names
        old_groups, new_groups = before["groups"], after["groups"]
        self.groups = {group: set(members) for group, members in new_groups.items()}
        self.changed_groups = {group for group in set(old_groups) | set(new_groups)
                               if set(old_groups.get(group, ())) != set(new_groups.get(group, ()))}
        self.members = {group: set(old_groups.get(group, ())) | set(new_groups.get(group, ()))
                        for group in set(old_groups) | set(new_groups)}

        def groups_of(groups, host):
            return {group for group, members in groups.items() if host in members}

        self.regrouped = {host for host in set(old_hosts) & self.hosts
                          if groups_of(old_groups, host) != groups_of(new_groups, host)}
        self.compose = set(before.get("compose", ())) | set(after.get("compose", ()))

    @property
    def changed(self):
        return bool(self.added or self.removed or self.attributes or self.changed_groups)

    def hosts_to_check(self):
        """The hosts still there whose own entry changed."""
        return self.added | set(self.attributes)

    def host_read(self, host, attribute):
        """Whether a read of a host's attribute, or of all of it where the
        attribute is None, may see the change. A composed variable follows any
        attribute, and any variable of a host whose groups changed may have
        changed with its group_vars."""
        if host in self.added or host in self.removed or host in self.regrouped:
            return True
        changed = self.attributes.get(host)
        return bool(changed) and (attribute is None or attribute in self.compose or attribute in changed)

    def affects(self, found):
        """Whether a read in some file may see the change (Read)."""
        if found.kind == "host":
            return self.host_read(found.target, found.attribute)
        if found.kind == "group":
            if found.target in self.changed_groups:
                return True
            return found.via_hostvars and any(self.host_read(host, found.attribute)
                                              for host in self.members.get(found.target, ()))
        if found.kind == "groups":
            return bool(self.changed_groups)
        if found.kind == "unknown":
            # A target the scan can't name, such as hostvars[freeipa_server.fqdn],
            # comes from files the apply left as they were, so it names a host
            # that was there before, never one the apply added.
            return any(self.host_read(host, found.attribute)
                       for host in set(self.attributes) | self.removed | self.regrouped)
        return self.changed


# --- Reads of other hosts ------------------------------------------------------

Read = collections.namedtuple("Read", "kind target attribute via_hostvars", defaults=(None, None, False))
Read.__doc__ = """One read of other hosts' variables or of groups, in a step's file.

kind is `host` (hostvars['<name>']), `group` (groups['<name>'], alone or as
hostvars' target), `groups` (groups[<expression>]), `unknown`
(hostvars[<expression>]) or `all` (hostvars on its own: every host);
attribute is what is read of a host, None where the scan can't tell."""

HOSTVARS = re.compile(r"\bhostvars\b")
GROUPS = re.compile(r"\bgroups\s*\[")
LITERAL = re.compile(r"""\s*(['"])([^'"]+)\1\s*""")
ACCESSOR = re.compile(r"""\s*(?:\.\s*([A-Za-z_]\w*)|\[\s*(['"])([^'"]+)\2\s*\])""")


def closing(text, start, opening, closer):
    """The index of the `closer` that closes the `opening` just before start,
    skipping quoted strings, or -1."""
    depth, quote = 1, None
    for index in range(start, len(text)):
        character = text[index]
        if quote:
            if character == quote:
                quote = None
        elif character in "'\"":
            quote = character
        elif character == opening:
            depth += 1
        elif character == closer:
            depth -= 1
            if depth == 0:
                return index
    return -1


def without_comments(text):
    """YAML's text without its comment lines. A template's are left, as a `#`
    line there may be rendered."""
    return "\n".join("" if line.lstrip().startswith("#") else line for line in text.splitlines())


def group_reads(text):
    """(group, position) for each groups[...] read: the group's name where it
    is a literal, else None."""
    found = []
    for match in GROUPS.finditer(text):
        end = closing(text, match.end(), "[", "]")
        if end >= 0:
            literal = LITERAL.fullmatch(text[match.end():end])
            found.append((literal.group(2) if literal else None, match.start()))
    return found


def reads(text):
    """Every read of other hosts' variables or of groups in a file's text."""
    found, spans = [], []
    for match in HOSTVARS.finditer(text):
        bracket = re.compile(r"\s*\[").match(text, match.end())
        start = bracket.end() if bracket else -1
        end = closing(text, start, "[", "]") if bracket else -1
        if end < 0:
            found.append(Read("all"))
            continue
        spans.append((start, end))
        target = text[start:end]
        accessor = ACCESSOR.match(text, end + 1)
        attribute = accessor and (accessor.group(1) or accessor.group(3))
        literal = LITERAL.fullmatch(target)
        groups = group_reads(target)
        if literal:
            found.append(Read("host", literal.group(2), attribute))
        elif target.strip() == "inventory_hostname":
            continue  # The host's own variables: its own change puts it in the check.
        elif groups:
            for group, _ in groups:
                found.append(Read("group", group, attribute, True) if group else Read("groups"))
        else:
            found.append(Read("unknown", None, attribute))
    for group, position in group_reads(text):
        if not any(start <= position < end for start, end in spans):
            found.append(Read("group", group) if group else Read("groups"))
    return found


# --- Output lookups ------------------------------------------------------------

Lookup = collections.namedtuple("Lookup", "step output indexed")
Lookup.__doc__ = """One cloud.terraform.tf_output lookup in a step's file.

step is the root its project_path names, with the workspace the lookup names,
or None where the path is not written there, as where it is a variable; output
is the output it reads, or None for all of them; indexed says that its value
is indexed by the host's own name, `[inventory_hostname]`."""

TF_OUTPUT = re.compile(r"""\blookup\(\s*(['"])cloud\.terraform\.tf_output\1""")
OUTPUT_NAME = re.compile(r"""\s*,\s*(['"])([A-Za-z0-9_]+)\1""")
PROJECT = re.compile(r"""\btofu/([a-z0-9-]+)\b""")
WORKSPACE = re.compile(r"""\bworkspace\s*=\s*(['"])([A-Za-z0-9_-]+)\1""")
INDEXED = re.compile(r"""\s*\[\s*inventory_hostname\s*\]""")


def lookups(text):
    """Every cloud.terraform.tf_output lookup in a file's text."""
    found = []
    for match in TF_OUTPUT.finditer(text):
        end = closing(text, text.index("(", match.start()) + 1, "(", ")")
        call = text[match.end():end if end >= 0 else len(text)]
        name = OUTPUT_NAME.match(call)
        project = PROJECT.search(call)
        workspace = WORKSPACE.search(call)
        step = project.group(1) + ("." + workspace.group(2) if workspace else "") if project else None
        found.append(Lookup(step, name.group(2) if name else None, end >= 0 and bool(INDEXED.match(text, end + 1))))
    return found


# --- A step's files ------------------------------------------------------------

SCANNED = (".yml", ".yaml", ".j2")
# Directories whose files no play templates: collections, the byte copies a
# role places on a host, and the templates tasks/exports.sh renders.
UNSCANNED = {"collections", ".terraform", "files", "exports"}

StepFile = collections.namedtuple("StepFile", "path reads lookups")


def step_files(paths, excepted=()):
    """The YAML and templates under a step's scan paths, with the reads and
    lookups in each, leaving out UNSCANNED and the hosts the step excepts."""
    names = []
    for path in paths:
        if os.path.isfile(os.path.join(TOP, path)):
            names.append(path)
        for parent, directories, files in os.walk(os.path.join(TOP, path)):
            directories[:] = sorted(name for name in directories if name not in UNSCANNED and name not in excepted)
            names.extend(os.path.relpath(os.path.join(parent, name), TOP) for name in sorted(files))
    found = []
    for path in names:
        if path.endswith(SCANNED):
            text = read(path)
            if not path.endswith(".j2"):
                text = without_comments(text)
            found.append(StepFile(path, reads(text), lookups(text)))
    return found


def location(path):
    """The part of an Ansible step a file's reads limit its check to: its host
    in host_vars, its group in group_vars, or None, the whole step."""
    match = re.search(r"(?:^|/)inventory/host_vars/([^/]+)/", path)
    if match:
        return match.group(1)
    match = re.search(r"(?:^|/)inventory/group_vars/(?:([^/]+)/|([^/]+?)(?:\.sops)?\.ya?ml$)", path)
    group = match and (match.group(1) or match.group(2))
    return group if group and group != "all" else None


# --- Deciding ------------------------------------------------------------------


class Step:
    """A candidate step's references, as its `references` task lists them:
    (kind, name, file) for each thing it reads, and the paths its files are
    scanned under, the hosts it excepts, and the host or group that a host's
    step covers."""

    def __init__(self, name, lines):
        self.name, self.references, self.scan, self.excepted, self.host = name, [], [], set(), None
        for line in lines:
            parts = line.split(" ", 2)
            if len(parts) != 3:
                continue
            if parts[0] == "scan":
                self.scan.append(parts[1])
            elif parts[0] == "except":
                self.excepted.add(parts[1])
            elif parts[0] == "host":
                self.host = parts[1]
            else:
                self.references.append(tuple(parts))
        self.ansible = name.startswith("ansible-")
        # A host's step scans its host's host_vars, which a group has none of.
        self.host_is_host = self.host is not None and any(
            path.endswith("/inventory/host_vars/" + self.host) for path in self.scan)


class Propagation:
    """What one apply changed: changed_outputs(), and an InventoryChange for
    each inventory source of the root. Without them, nothing was measured, and
    all of the step counts as changed."""

    def __init__(self, step, outputs=None, inventory=None):
        self.step, self.root = step, step.split(".")[0]
        self.narrow = outputs is not None
        self.outputs, self.inventory = outputs or {}, inventory or {}

    def task(self, candidate, files=()):
        """The task that propagates the apply to a candidate Step, or None.
        files are the candidate's StepFile list, which only a narrowed
        propagation reads."""
        parts, whole = [], False

        def add(part):
            nonlocal whole
            if part is None:
                whole = True
            elif part not in parts:
                parts.append(part)

        def consider(lookup, path):
            changed = (ALL if self.outputs else None) if lookup.output is None else self.outputs.get(lookup.output)
            if changed is None:
                return
            if lookup.indexed and isinstance(changed, set):
                for host in sorted(changed):
                    add(host)
            else:
                add(location(path))

        by_path = {found.path: found for found in files}
        unnamed = [(found.path, lookup) for found in files for lookup in found.lookups if lookup.step is None]
        for kind, name, where in candidate.references:
            if kind == "outputs" and name in (self.root, self.step):
                if not self.narrow:
                    add(location(where))
                    continue
                found = by_path.get(where)
                mine = [lookup for lookup in (found.lookups if found else ())
                        if lookup.step in (self.root, self.step, None)]
                if mine:
                    for lookup in mine:
                        consider(lookup, where)
                elif unnamed:
                    # The file names the root's path without looking it up, as a
                    # role's defaults do for its lookup's project_path variable.
                    for path, lookup in unnamed:
                        consider(lookup, path)
                elif self.outputs:
                    add(location(where))
            elif kind == "inventory" and state_key(self.root).search(read(name)):
                if not self.narrow:
                    add(location(where))
                    continue
                change = self.inventory.get(name)
                if change is None or not change.changed:
                    continue
                if not candidate.ansible:
                    add(None)
                    continue
                for host in sorted(change.hosts_to_check()):
                    add(host)
                for found in files:
                    if any(change.affects(each) for each in found.reads):
                        add(location(found.path))
        if whole or (parts and not candidate.ansible):
            return candidate.name + ":plan"
        parts = [part for part in parts if part not in candidate.excepted and self.covers(candidate, part)]
        return f"{candidate.name}:check LIMIT={','.join(parts)}" if parts else None

    def covers(self, candidate, part):
        """Whether a host's step may cover a part of a limit. What the applied
        root's inventory sources say is all that is known: a name they don't
        list may be covered, but a host they list is covered only by its own
        step, or by a group they say it is in."""
        if candidate.host is None or not self.inventory:
            return True
        hosts = set().union(*(change.hosts for change in self.inventory.values()))
        groups = collections.defaultdict(set)
        for change in self.inventory.values():
            for group, members in change.groups.items():
                groups[group] |= members
        if candidate.host in hosts:
            covered = {candidate.host}
        elif candidate.host in groups:
            covered = groups[candidate.host]
        else:
            # A host of another root's, or a group the sources don't make:
            # only a host of these sources can be ruled out, and only by a host.
            return not (candidate.host_is_host and part in hosts)
        if part in hosts:
            return part in covered
        if part in groups:
            return bool(groups[part] & covered)
        return True


def candidate(name):
    return Step(name, run([os.environ["TASK"], "--silent", name + ":references"]).splitlines())


def main(argv):
    if len(argv) == 2 and argv[0] == "snapshot":
        json.dump(to_snapshot(take_snapshot(argv[1])), sys.stdout, sort_keys=True)
        sys.stdout.write("\n")
        return 0
    if len(argv) not in (1, 3) or (len(argv) == 3 and argv[1] != "--before"):
        sys.stderr.write(__doc__)
        return 2
    propagation = Propagation(argv[0])
    if len(argv) == 3 and os.path.isfile(argv[2]):
        with open(argv[2], encoding="utf-8") as handle:
            before = json.load(handle)
        after = take_snapshot(argv[0])
        propagation = Propagation(argv[0], changed_outputs(before["outputs"], after["outputs"]), {
            source: InventoryChange(before["inventory"].get(source, EMPTY_SOURCE), state)
            for source, state in after["inventory"].items()
        })
    for name in os.environ["STEPS"].split():
        if name == propagation.root or name.startswith(propagation.root + "."):
            continue
        step = candidate(name)
        task = propagation.task(step, step_files(step.scan, step.excepted) if propagation.narrow else ())
        if task:
            print(task, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
