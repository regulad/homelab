# ansible: the OAuth client the tailscale role signs in to Tailscale's API
# with, in both Ansible stages, to mint a one-off auth key for a node it joins
# and to retag a joined node. It carries the owner tag alone, which owns every
# other tag the policy defines (acl.tf), so it may assign any of them. Its
# secret does not expire; replacing the client (tofu apply -replace) rotates
# it, and its next reader takes the new one.
resource "tailscale_oauth_client" "ansible" {
  description = "ansible"
  scopes      = ["auth_keys", "devices:core"]
  tags        = [local.ansible_tag]

  # After the policy that defines its tag: Tailscale refuses a client whose
  # tag the policy doesn't define yet ("requested tags [tag:ansible] are
  # invalid or not permitted").
  depends_on = [tailscale_acl.policy]
}
