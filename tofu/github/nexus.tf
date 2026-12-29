# The passwords of the Nexus users that regulad's repositories' CI logs in as.
# Their Actions secrets carry them, and ansible-generated's nexus_servers.yml
# sets them on Nexus from the nexus_ci_passwords output. Replacing one rotates
# it: apply this workspace, then nexus_servers' nexus_security.
resource "random_password" "nexus_ci" {
  for_each = local.personal ? toset(["svc-redroid", "nx-aaoracled", "svc-doppelganger-ci", "svc-lime-ci"]) : toset([])

  length  = 32
  special = false
}

output "nexus_ci_passwords" {
  value     = { for user, password in random_password.nexus_ci : user => password.result }
  sensitive = true
}
