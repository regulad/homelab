# mail-relay: the password of each guest's FreeIPA mail account, null-<name>,
# its Postfix's login to mail.regulad.xyz (ansible-common's mail_relay role).
# ansible-generated's group_vars/gonkputer.yml reads them from the
# mail_relay_passwords output. Replacing one rotates it: apply, then
# maintenance.yml --tags mail-password-reset and site.yml --tags mail_relay,
# each limited to the guest.

locals {
  # The guests Ansible configures: every container with an HA resource, and
  # the VMs that cannot boot with cloud-init.
  mail_relay_guests = setunion(keys(local.ha_containers), [
    proxmox_virtual_environment_vm.aboriginal.name,
    proxmox_virtual_environment_vm.dodo.name,
    proxmox_virtual_environment_vm.vkasm.name,
  ])
}

resource "random_password" "mail_relay" {
  for_each = local.mail_relay_guests

  length  = 32
  special = false
}

# By the guest's inventory name. A container's key is its label, which writes
# each "-" of the guest's name as "_"; a hostname holds no "_", so writing each
# back as "-" gives the name.
output "mail_relay_passwords" {
  value     = { for name, password in random_password.mail_relay : "${replace(name, "_", "-")}.${local.guest_domain}" => password.result }
  sensitive = true
}
