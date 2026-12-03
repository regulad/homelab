# The doppelganger project's generated passwords. Replacing one rotates it:
#
# - database: the postgres role's, which Supabase never returns. Apply.
# - smtp: svc-doppelganger-supabase's, Auth's login to mail's SMTP, which
#   wako's FreeIPA account takes from the smtp_password output. Apply, then
#   ansible-generated's freeipa_users on wako with
#   freeipa_users_update_password=always, as the role sets a password only
#   when it creates the account.
resource "random_password" "database" {
  length  = 32
  special = false
}

resource "random_password" "smtp" {
  length  = 32
  special = false
}

output "smtp_password" {
  value     = random_password.smtp.result
  sensitive = true
}
