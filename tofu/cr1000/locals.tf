locals {
  # The homelab's addresses, as ansible-generated declares them.
  homelab = yamldecode(file("${path.module}/../../ansible-generated/inventory/group_vars/all.yml"))
}
