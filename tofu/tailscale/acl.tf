# policy: the tailnet's policy file, from policy.hujson.tftpl. The template is
# the policy, comments and all, with the resolvers' and the Oracle VCN's
# addresses filled in from locals.tf, which also feeds dns.tf. Tailscale
# validates the policy and runs its tests before accepting it, so a failing
# test fails the apply and leaves the tailnet as it was.

locals {
  # The tag the ansible OAuth client carries alone (oauth-client-ansible.tf),
  # which owns every other tag beside the tailnet's admins: a client with
  # several tags may mint keys only for tags its own tags own, as Tailscale's
  # guide to OAuth clients sets out, so carrying all of them let it mint none
  # ("requested tags [tag:server] are invalid or not permitted").
  ansible_tag = "tag:ansible"

  policy = templatefile("${path.module}/policy.hujson.tftpl", {
    oracle      = local.oracle
    resolvers   = local.resolvers
    ansible_tag = local.ansible_tag
    tag_owners  = ["autogroup:admin", local.ansible_tag]
  })
}

resource "tailscale_acl" "policy" {
  acl = local.policy

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}
