# nodes: the cluster's nodes in Ansible's inventory, as the hop to their
# containers.

# Mitogen reaches a container through its node (ansible-generated's
# group_vars/proxmox_containers.yml), which must be an inventory host of its own.
# Each is in proxmox_nodes and unmanaged, in no OS group, and so not generated:
# no ansible-generated play targets it, as ansible-hardware configures the nodes.
resource "ansible_host" "node" {
  for_each = local.nodes

  name   = each.value
  groups = ["proxmox_nodes", "unmanaged"]
}
