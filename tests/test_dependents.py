"""Tests of tasks/dependents.py: what an apply's propagation reads in a step's
files, how it compares the snapshots taken before and after the apply, and the
tasks it prints for each step that reads the applied one."""
import json
import os
import shutil
import sys
import tempfile
import unittest
from unittest import mock

from support import REPOSITORY, load_source

dependents = load_source("dependents", os.path.join(REPOSITORY, "tasks", "dependents.py"))
Read, Lookup, ALL = dependents.Read, dependents.Lookup, dependents.ALL

GONKPUTER_SOURCE = """\
plugin: cloud.terraform.terraform_state
backend_config:
  key: gonkputer/terraform.tfstate
hostnames:
  - name
compose:
  ansible_host: name
  eth0_mac_address: variables.value.mac
keyed_groups:
  - key: groups
"""

GRAPH = """\
@all:
  |--@ungrouped:
  |--@generated:
  |  |--@gonkputer:
  |  |  |--a.regulad.internal
  |  |  |--b.regulad.internal
  |  |--@nexus_servers:
  |  |  |--nexus.regulad.internal
  |--@debian:
  |  |--a.regulad.internal
"""


def inventory(hosts, groups):
    """An inventory source's half of a snapshot."""
    return {"hosts": hosts, "groups": groups, "compose": ["ansible_host", "eth0_mac_address"]}


class TreeTestCase(unittest.TestCase):
    """A test whose repository is a scratch tree, removed after it."""

    def setUp(self):
        self.top = tempfile.mkdtemp(prefix="dependents-tests-")
        self.addCleanup(shutil.rmtree, self.top, True)
        patch = mock.patch.object(dependents, "TOP", self.top)
        patch.start()
        self.addCleanup(patch.stop)

    def write(self, path, text=""):
        full = os.path.join(self.top, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as handle:
            handle.write(text)
        return path


class DigestTest(unittest.TestCase):
    def test_a_digest_ignores_key_order(self):
        self.assertEqual(dependents.digest({"a": 1, "b": [2]}), dependents.digest({"b": [2], "a": 1}))
        self.assertNotEqual(dependents.digest({"a": 1}), dependents.digest({"a": 2}))

    def test_a_map_output_has_a_digest_per_entry(self):
        digests = dependents.output_digests({"m": {"value": {"x": "1", "y": "2"}}, "s": {"value": "3"}})
        self.assertEqual(set(digests["m"]["keys"]), {"x", "y"})
        self.assertNotIn("keys", digests["s"])

    def test_the_snapshot_on_disk_holds_no_value_or_key(self):
        state = {"outputs": dependents.output_digests({"m": {"value": {"secret-key": "secret-value"}}}), "inventory": {}}
        text = json.dumps(dependents.to_snapshot(state))
        self.assertNotIn("secret-key", text)
        self.assertNotIn("secret-value", text)


class ChangedOutputsTest(unittest.TestCase):
    def changed(self, before, after):
        old = dependents.to_snapshot({"outputs": dependents.output_digests(before), "inventory": {}})["outputs"]
        return dependents.changed_outputs(old, dependents.output_digests(after))

    def test_an_unchanged_output_is_left_out(self):
        self.assertEqual(self.changed({"o": {"value": 1}}, {"o": {"value": 1}}), {})

    def test_an_added_or_removed_output_changed_whole(self):
        self.assertEqual(self.changed({"o": {"value": 1}}, {"p": {"value": 1}}), {"o": ALL, "p": ALL})

    def test_a_scalar_that_changed_changed_whole(self):
        self.assertEqual(self.changed({"o": {"value": 1}}, {"o": {"value": 2}}), {"o": ALL})

    def test_a_map_names_its_changed_and_added_entries(self):
        before = {"m": {"value": {"a": 1, "b": 2, "c": 3}}}
        after = {"m": {"value": {"a": 1, "b": 9, "d": 4}}}
        self.assertEqual(self.changed(before, after), {"m": {"b", "d"}})

    def test_a_map_that_only_lost_entries_changed_with_none_named(self):
        self.assertEqual(self.changed({"m": {"value": {"a": 1, "b": 2}}}, {"m": {"value": {"a": 1}}}), {"m": set()})

    def test_a_map_that_became_a_scalar_changed_whole(self):
        self.assertEqual(self.changed({"m": {"value": {"a": 1}}}, {"m": {"value": "a"}}), {"m": ALL})


class InventoryParsingTest(unittest.TestCase):
    def test_the_hostname_attribute(self):
        self.assertEqual(dependents.hostname_attribute(GONKPUTER_SOURCE), "name")
        self.assertEqual(dependents.hostname_attribute("hostnames:\n  - display_name\n"), "display_name")

    def test_the_composed_variables(self):
        self.assertEqual(dependents.compose_keys(GONKPUTER_SOURCE), ["ansible_host", "eth0_mac_address"])

    def test_the_graph_lists_each_group_with_its_child_groups_hosts(self):
        groups = dependents.graph_groups(GRAPH)
        self.assertEqual(groups["gonkputer"], ["a.regulad.internal", "b.regulad.internal"])
        self.assertEqual(groups["generated"], ["a.regulad.internal", "b.regulad.internal", "nexus.regulad.internal"])
        self.assertEqual(groups["debian"], ["a.regulad.internal"])
        self.assertEqual(groups["ungrouped"], [])
        self.assertEqual(len(groups["all"]), 3)

    def test_an_ansible_hosts_variables_are_attributes_of_their_own(self):
        resources = [{"type": "ansible_host", "instances": [{"attributes": {
            "name": "a.regulad.internal", "groups": ["gonkputer"], "id": "a",
            "variables": {"type": "map", "value": {"proxmox_vmid": "218", "groups": "shadowed"}},
        }}]}]
        hosts = dependents.host_attributes(resources, "name")
        self.assertEqual(set(hosts["a.regulad.internal"]), {"name", "groups", "id", "proxmox_vmid"})
        self.assertEqual(hosts["a.regulad.internal"]["groups"], dependents.digest("shadowed"))

    def test_an_instance_without_its_name_is_no_host(self):
        self.assertEqual(dependents.host_attributes([{"instances": [{"attributes": {"id": "x"}}]}], "name"), {})

    def test_the_cache_payload_is_unwrapped(self):
        directory = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, directory)
        path = os.path.join(directory, "entry")
        with open(path, "w") as handle:
            json.dump({"__payload__": json.dumps([{"type": "ansible_host"}])}, handle)
        self.assertEqual(dependents.cache_payload(path), [{"type": "ansible_host"}])


class InventoryChangeTest(unittest.TestCase):
    def change(self, before, after):
        return dependents.InventoryChange(before, after)

    def setUp(self):
        self.hosts = {"a": {"name": "1", "mac": "2"}, "b": {"name": "3", "mac": "4"}}
        self.groups = {"all": ["a", "b"], "web": ["a"], "db": ["b"]}

    def test_nothing_changed(self):
        change = self.change(inventory(self.hosts, self.groups), inventory(self.hosts, self.groups))
        self.assertFalse(change.changed)
        self.assertEqual(change.hosts_to_check(), set())

    def test_an_added_host_is_checked_and_its_groups_changed(self):
        hosts = dict(self.hosts, c={"name": "5"})
        groups = dict(self.groups, all=["a", "b", "c"], web=["a", "c"])
        change = self.change(inventory(self.hosts, self.groups), inventory(hosts, groups))
        self.assertEqual(change.hosts_to_check(), {"c"})
        self.assertEqual(change.changed_groups, {"all", "web"})
        self.assertEqual(change.regrouped, set())

    def test_a_removed_host_is_not_checked(self):
        change = self.change(inventory(self.hosts, self.groups), inventory({"a": self.hosts["a"]}, {"all": ["a"]}))
        self.assertTrue(change.changed)
        self.assertEqual(change.hosts_to_check(), set())
        self.assertTrue(change.host_read("b", "anything"))

    def test_a_read_sees_only_the_attribute_that_changed(self):
        hosts = dict(self.hosts, b={"name": "3", "mac": "changed"})
        change = self.change(inventory(self.hosts, self.groups), inventory(hosts, self.groups))
        self.assertEqual(change.hosts_to_check(), {"b"})
        self.assertTrue(change.host_read("b", "mac"))
        self.assertTrue(change.host_read("b", None))
        self.assertFalse(change.host_read("b", "name"))
        self.assertFalse(change.host_read("a", "mac"))

    def test_a_composed_variable_follows_any_attribute(self):
        hosts = dict(self.hosts, b={"name": "3", "mac": "changed"})
        change = self.change(inventory(self.hosts, self.groups), inventory(hosts, self.groups))
        self.assertTrue(change.host_read("b", "ansible_host"))

    def test_any_variable_of_a_regrouped_host_may_have_changed(self):
        groups = dict(self.groups, web=["a", "b"])
        change = self.change(inventory(self.hosts, self.groups), inventory(self.hosts, groups))
        self.assertEqual(change.regrouped, {"b"})
        self.assertTrue(change.host_read("b", "from_group_vars"))

    def test_reads_of_groups(self):
        hosts = dict(self.hosts, b={"name": "3", "mac": "changed"})
        change = self.change(inventory(self.hosts, self.groups), inventory(hosts, self.groups))
        self.assertTrue(change.affects(Read("group", "db", "mac", True)))
        self.assertFalse(change.affects(Read("group", "db", "name", True)))
        self.assertFalse(change.affects(Read("group", "db")))
        self.assertFalse(change.affects(Read("group", "web", None, True)))
        self.assertFalse(change.affects(Read("groups")))
        self.assertTrue(change.affects(Read("all")))

    def test_a_bare_group_read_sees_its_membership(self):
        groups = dict(self.groups, db=["a", "b"])
        change = self.change(inventory(self.hosts, self.groups), inventory(self.hosts, groups))
        self.assertTrue(change.affects(Read("group", "db")))
        self.assertFalse(change.affects(Read("group", "web")))
        self.assertTrue(change.affects(Read("groups")))

    def test_an_unnamed_target_is_never_a_host_the_apply_added(self):
        hosts = dict(self.hosts, c={"name": "5"})
        change = self.change(inventory(self.hosts, self.groups), inventory(hosts, dict(self.groups, all=["a", "b", "c"])))
        self.assertFalse(change.affects(Read("unknown", None, "mac")))
        modified = self.change(inventory(self.hosts, self.groups),
                               inventory(dict(self.hosts, a={"name": "1", "mac": "x"}), self.groups))
        self.assertTrue(modified.affects(Read("unknown", None, "mac")))
        self.assertFalse(modified.affects(Read("unknown", None, "name")))


class ReadsTest(unittest.TestCase):
    def test_a_literal_host_and_its_attribute(self):
        self.assertEqual(dependents.reads("{{ hostvars['riko'].ipv6_address }}"), [Read("host", "riko", "ipv6_address")])
        self.assertEqual(dependents.reads('{{ hostvars["mail"]["domain"] }}'), [Read("host", "mail", "domain")])
        self.assertEqual(dependents.reads("{% set b = hostvars['bailout'] %}"), [Read("host", "bailout", None)])

    def test_a_group_as_target(self):
        self.assertEqual(dependents.reads("{{ hostvars[groups['nexus_servers'] | first].nexus_url }}"),
                         [Read("group", "nexus_servers", "nexus_url", True)])

    def test_a_bare_group(self):
        self.assertEqual(dependents.reads("{% for h in groups['exported'] %}"), [Read("group", "exported")])
        self.assertEqual(dependents.reads("{{ groups[name] }}"), [Read("groups")])

    def test_an_expression_as_target(self):
        self.assertEqual(dependents.reads("{{ hostvars[freeipa_server.fqdn].eth0_mac_address }}"),
                         [Read("unknown", None, "eth0_mac_address")])

    def test_the_hosts_own_variables_are_no_read_of_another(self):
        self.assertEqual(dependents.reads("{{ hostvars[inventory_hostname].x }}"), [])

    def test_hostvars_on_its_own_reads_every_host(self):
        self.assertEqual(dependents.reads("{{ hostvars | dict2items }}"), [Read("all")])

    def test_brackets_in_quotes_are_skipped(self):
        self.assertEqual(dependents.reads("{{ hostvars['a]b'].c }}"), [Read("host", "a]b", "c")])

    def test_yaml_comments_are_left_out(self):
        text = dependents.without_comments("# reads it through hostvars.\nx: \"{{ hostvars['a'].b }}\"\n")
        self.assertEqual(dependents.reads(text), [Read("host", "a", "b")])


class LookupsTest(unittest.TestCase):
    def test_a_lookup_by_name_indexed_by_the_host(self):
        text = """{{ lookup('cloud.terraform.tf_output', 'mail_relay_passwords',
            project_path=inventory_dir ~ '/../../tofu/gonkputer',
            binary_path=lookup('ansible.builtin.pipe', 'command -v tofu-gonkputer'))[inventory_hostname] }}"""
        self.assertEqual(dependents.lookups(text), [Lookup("gonkputer", "mail_relay_passwords", True)])

    def test_a_lookup_of_every_output_in_a_workspace(self):
        text = """{{ lookup('cloud.terraform.tf_output',
            project_path=inventory_dir ~ '/../../tofu/stripe', workspace='live',
            binary_path=lookup('ansible.builtin.pipe', 'command -v tofu')) }}"""
        self.assertEqual(dependents.lookups(text), [Lookup("stripe.live", None, False)])

    def test_a_lookup_whose_root_is_a_variable(self):
        text = "{{ lookup('cloud.terraform.tf_output', 'restic', project_path=restic_tofu_root) }}"
        self.assertEqual(dependents.lookups(text), [Lookup(None, "restic", False)])


class LocationTest(unittest.TestCase):
    def test_locations(self):
        cases = {
            "ansible-generated/inventory/host_vars/pbs.regulad.internal/main.yml": "pbs.regulad.internal",
            "ansible-generated/inventory/group_vars/gonkputer.yml": "gonkputer",
            "ansible-generated/inventory/group_vars/oci.sops.yml": "oci",
            "ansible-generated/inventory/group_vars/web/main.yaml": "web",
            "ansible-generated/inventory/group_vars/all.yml": None,
            "ansible-generated/inventory/group_vars/all/main.yml": None,
            "ansible-generated/inventory/gonkputer.terraform_state.yml": None,
            "ansible-common/roles/restic/defaults/main.yml": None,
            "Taskfile.yml": None,
        }
        for path, part in cases.items():
            with self.subTest(path=path):
                self.assertEqual(dependents.location(path), part)


class StepFilesTest(TreeTestCase):
    def test_a_steps_files_leave_out_what_no_play_templates(self):
        self.write("stage/inventory/host_vars/a/main.yml", "x: \"{{ hostvars['b'].y }}\"\n")
        self.write("stage/inventory/host_vars/skipped/main.yml", "x: \"{{ hostvars['b'].y }}\"\n")
        self.write("stage/roles/r/files/copied.j2", "{{ hostvars['b'].y }}")
        self.write("stage/exports/rendered.j2", "{{ hostvars['b'].y }}")
        self.write("stage/collections/c/x.yml", "{{ hostvars['b'].y }}")
        self.write("stage/roles/r/templates/t.j2", "# {{ hostvars['c'].z }}")
        self.write("stage/roles/r/tasks/main.yml", "# {{ hostvars['c'].z }}\n")
        found = {each.path: each.reads for each in dependents.step_files(["stage"], {"skipped"})}
        self.assertEqual(found, {
            "stage/inventory/host_vars/a/main.yml": [Read("host", "b", "y")],
            "stage/roles/r/templates/t.j2": [Read("host", "c", "z")],
            "stage/roles/r/tasks/main.yml": [],
        })


def step(name, *lines):
    return dependents.Step(name, list(lines))


class PropagationTest(TreeTestCase):
    def setUp(self):
        super().setUp()
        self.write("stage/inventory/gonkputer.terraform_state.yml", GONKPUTER_SOURCE)
        self.write("stage/inventory/oracle.terraform_state.yml", GONKPUTER_SOURCE.replace("gonkputer/", "oracle/"))
        self.indexed = self.write("stage/inventory/group_vars/gonkputer.yml", (
            "p: \"{{ lookup('cloud.terraform.tf_output', 'passwords', project_path=inventory_dir ~ "
            "'/../../tofu/gonkputer')[inventory_hostname] }}\"\n"))
        self.whole = self.write("stage/inventory/group_vars/all.yml", (
            "u: \"{{ lookup('cloud.terraform.tf_output', 'users', project_path=inventory_dir ~ "
            "'/../../tofu/gonkputer') }}\"\n"))
        self.host = self.write("stage/inventory/host_vars/git.regulad.internal/main.yml", (
            "t: \"{{ lookup('cloud.terraform.tf_output', 'tokens', project_path=inventory_dir ~ "
            "'/../../tofu/gonkputer') }}\"\n"))
        self.reader = self.write("stage/inventory/host_vars/arawi.regulad.internal/config/dns.xml.j2",
                                 "{{ hostvars['a.regulad.internal'].eth0_mac_address }}")
        self.stage = step(
            "ansible-stage",
            "inventory stage/inventory/gonkputer.terraform_state.yml stage/inventory/gonkputer.terraform_state.yml",
            "inventory stage/inventory/oracle.terraform_state.yml stage/inventory/oracle.terraform_state.yml",
            "outputs gonkputer " + self.indexed, "outputs gonkputer " + self.whole, "outputs gonkputer " + self.host,
            "scan stage -", "except memory.regulad.internal -")
        self.files = dependents.step_files(self.stage.scan, self.stage.excepted)
        self.root = step("authentik", "outputs gonkputer tofu/authentik/remote.tf", "scan tofu/authentik -")

    def narrowed(self, outputs=None, hosts_before=None, hosts_after=None, groups_before=None, groups_after=None):
        hosts = {"a.regulad.internal": {"name": "1"}, "b.regulad.internal": {"name": "2"}}
        groups = {"all": sorted(hosts), "gonkputer": sorted(hosts)}
        change = dependents.InventoryChange(inventory(hosts_before or hosts, groups_before or groups),
                                            inventory(hosts_after or hosts, groups_after or groups))
        return dependents.Propagation("gonkputer", outputs or {},
                                      {"stage/inventory/gonkputer.terraform_state.yml": change})

    def test_without_a_snapshot_each_reader_propagates_by_where_it_is(self):
        propagation = dependents.Propagation("gonkputer")
        self.assertEqual(propagation.task(self.stage), "ansible-stage:plan")
        self.assertEqual(propagation.task(self.root), "authentik:plan")
        host_only = step("ansible-stage", "outputs gonkputer " + self.host, "outputs gonkputer " + self.indexed)
        self.assertEqual(propagation.task(host_only), "ansible-stage:check LIMIT=git.regulad.internal,gonkputer")
        self.assertIsNone(propagation.task(step("ansible-other", "outputs oracle " + self.host)))

    def test_an_apply_that_changed_nothing_propagates_nothing(self):
        propagation = self.narrowed()
        self.assertIsNone(propagation.task(self.stage, self.files))
        self.assertIsNone(propagation.task(self.root))

    def test_an_indexed_map_checks_the_hosts_whose_entries_changed(self):
        propagation = self.narrowed({"passwords": {"pbs.regulad.internal"}})
        self.assertEqual(propagation.task(self.stage, self.files), "ansible-stage:check LIMIT=pbs.regulad.internal")
        self.assertEqual(propagation.task(self.root), "authentik:plan")

    def test_a_map_that_only_lost_entries_checks_no_host(self):
        self.assertIsNone(self.narrowed({"passwords": set()}).task(self.stage, self.files))

    def test_a_lookup_not_indexed_checks_where_it_is(self):
        self.assertEqual(self.narrowed({"tokens": ALL}).task(self.stage, self.files),
                         "ansible-stage:check LIMIT=git.regulad.internal")
        self.assertEqual(self.narrowed({"users": {"someone"}}).task(self.stage, self.files), "ansible-stage:plan")

    def test_an_excepted_host_is_left_to_its_own_step(self):
        propagation = self.narrowed({"passwords": {"memory.regulad.internal"}})
        self.assertIsNone(propagation.task(self.stage, self.files))

    def test_a_path_named_without_a_lookup_follows_the_steps_unnamed_lookups(self):
        defaults = self.write("stage/roles/restic/defaults/main.yml", 'restic_tofu_root: "{{ role_path }}/../tofu/backblaze"\n')
        self.write("stage/roles/restic/tasks/outputs.yml",
                   "k: \"{{ lookup('cloud.terraform.tf_output', 'restic', project_path=restic_tofu_root) }}\"\n")
        reader = step("ansible-stage", "outputs backblaze " + defaults, "scan stage -")
        files = dependents.step_files(reader.scan)
        added = dependents.Propagation("backblaze", {"pbs": ALL}, {})
        self.assertIsNone(added.task(reader, files))
        changed = dependents.Propagation("backblaze", {"restic": ALL}, {})
        self.assertEqual(changed.task(reader, files), "ansible-stage:plan")

    def test_an_added_host_checks_that_host(self):
        hosts = {"a.regulad.internal": {"name": "1"}, "b.regulad.internal": {"name": "2"}}
        groups = {"all": sorted(hosts), "gonkputer": sorted(hosts)}
        after = dict(hosts, **{"pbs.regulad.internal": {"name": "3"}})
        propagation = self.narrowed(hosts_after=after,
                                    groups_after={"all": sorted(after), "gonkputer": sorted(after)},
                                    groups_before=groups)
        self.assertEqual(propagation.task(self.stage, self.files), "ansible-stage:check LIMIT=pbs.regulad.internal")
        self.assertIsNone(propagation.task(self.root))
        self.assertEqual(propagation.task(step("exports", "inventory stage/inventory/gonkputer.terraform_state.yml x")),
                         "exports:plan")

    def test_a_changed_host_checks_it_and_the_hosts_that_read_it(self):
        hosts = {"a.regulad.internal": {"name": "1"}, "b.regulad.internal": {"name": "2"}}
        propagation = self.narrowed(hosts_after=dict(hosts, **{"a.regulad.internal": {"name": "changed"}}))
        self.assertEqual(propagation.task(self.stage, self.files),
                         "ansible-stage:check LIMIT=a.regulad.internal,arawi.regulad.internal")
        other = self.narrowed(hosts_after=dict(hosts, **{"b.regulad.internal": {"name": "changed"}}))
        self.assertEqual(other.task(self.stage, self.files), "ansible-stage:check LIMIT=b.regulad.internal")

    def test_a_hosts_step_covers_only_its_own_host(self):
        hosts = {"a.regulad.internal": {"name": "1"}, "b.regulad.internal": {"name": "2"}}
        self.write("stage/inventory/host_vars/memory.regulad.internal/main.yml")
        own = step("ansible-stage--memory",
                   "inventory stage/inventory/gonkputer.terraform_state.yml stage/inventory/gonkputer.terraform_state.yml",
                   "scan stage/inventory/host_vars/memory.regulad.internal -", "host memory.regulad.internal -")
        propagation = self.narrowed(hosts_after=dict(hosts, **{"a.regulad.internal": {"name": "changed"}}))
        self.assertIsNone(propagation.task(own, dependents.step_files(own.scan)))
        group = step("ansible-stage--switches",
                     "inventory stage/inventory/gonkputer.terraform_state.yml stage/inventory/gonkputer.terraform_state.yml",
                     "host ciscosmb -")
        self.assertEqual(propagation.task(group), "ansible-stage--switches:check LIMIT=a.regulad.internal")


class MainTest(TreeTestCase):
    """main() without a snapshot, with a stand-in for go-task that lists each
    step's references."""

    def test_each_reading_step_propagates_in_the_pipelines_order(self):
        self.write("stage/inventory/host_vars/git.regulad.internal/main.yml")
        references = {
            "gonkputer": "scan tofu/gonkputer -\n",
            "authentik": "outputs gonkputer tofu/authentik/remote.tf\n",
            "cloudflare": "outputs oracle tofu/cloudflare/remote.tf\n",
            "ansible-stage": "outputs gonkputer stage/inventory/host_vars/git.regulad.internal/main.yml\n",
        }
        task = self.write("task", f"#!{sys.executable}\nimport json, sys\n"
                          f"print(json.loads({json.dumps(references)!r})[sys.argv[2].split(':')[0]], end='')\n")
        os.chmod(os.path.join(self.top, task), 0o755)
        environment = {"TASK": os.path.join(self.top, task), "STEPS": "gonkputer authentik cloudflare ansible-stage"}
        with mock.patch.dict(os.environ, environment), mock.patch("sys.stdout") as stdout:
            self.assertEqual(dependents.main(["gonkputer"]), 0)
        printed = "".join(call.args[0] for call in stdout.write.call_args_list)
        self.assertEqual(printed, "authentik:plan\nansible-stage:check LIMIT=git.regulad.internal\n")

    def test_a_wrong_command_line_prints_the_usage(self):
        with mock.patch("sys.stderr"):
            self.assertEqual(dependents.main(["gonkputer", "--after", "x"]), 2)


if __name__ == "__main__":
    unittest.main()
