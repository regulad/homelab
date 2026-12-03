# ansible: the OAuth client the tailscale role signs in to Tailscale's API
# with, in both Ansible stages, to mint a one-off auth key for a node it joins
# and to retag a joined node. It may assign any tag the policy defines
# (acl.tf). Its secret does not expire; replacing the client (tofu apply
# -replace) rotates it, and its next reader takes the new one.
resource "tailscale_oauth_client" "ansible" {
  description = "ansible"
  scopes      = ["auth_keys", "devices:core"]
  tags        = local.policy_tags
}
