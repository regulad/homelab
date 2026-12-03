# mail-relay: the password of each instance's FreeIPA mail account,
# null-<name>, its Postfix's login to mail.regulad.xyz (ansible-common's
# mail_relay role). ansible-generated's group_vars/oci.yml reads them from the
# mail_relay_passwords output. Replacing one rotates it: apply, then
# maintenance.yml --tags mail-password-reset and site.yml --tags mail_relay,
# each limited to the instance.
resource "random_password" "mail_relay" {
  # By display name, which is each instance's name in ansible-generated's
  # inventory (inventory/oracle.terraform_state.yml).
  for_each = toset([
    for instance in [
      oci_core_instance.bailout,
      oci_core_instance.livekit,
      oci_core_instance.mail,
      oci_core_instance.pihole2,
      oci_core_instance.riko,
      oci_core_instance.router,
      oci_core_instance.web,
    ] : instance.display_name
  ])

  length  = 32
  special = false
}

output "mail_relay_passwords" {
  value     = { for name, password in random_password.mail_relay : name => password.result }
  sensitive = true
}
