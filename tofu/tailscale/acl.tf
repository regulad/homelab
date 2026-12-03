# policy: the tailnet's policy file, from policy.hujson.tftpl. The template is
# the policy, comments and all, with the resolvers' and the Oracle VCN's
# addresses filled in from locals.tf, which also feeds dns.tf. Tailscale
# validates the policy and runs its tests before accepting it, so a failing
# test fails the apply and leaves the tailnet as it was.

locals {
  policy = templatefile("${path.module}/policy.hujson.tftpl", {
    oracle    = local.oracle
    resolvers = local.resolvers
  })

  # The tags the policy defines: the keys of its tagOwners, the only keys in
  # it that are tags, each followed by its list of owners.
  policy_tags = sort(distinct(flatten(regexall("\"(tag:[a-z0-9-]+)\":\\s*\\[", local.policy))))
}

resource "tailscale_acl" "policy" {
  acl = local.policy

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}
