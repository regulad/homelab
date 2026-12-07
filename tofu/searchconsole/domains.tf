# Every Cloudflare zone, verified as a Search Console Domain property by
# tofu-searchconsole through a DNS record of its own, with Parker's Google
# account added as an owner.

locals {
  # Parker's Google account, which tofu-searchconsole makes an owner of each
  # domain: a delegated one, as it places no token of its own.
  owner_email = "parkeredwardwahle2017@gmail.com"
}

# tofu-searchconsole's token for each domain. A token belongs to the account
# that asks for it, so this one verifies tofu-searchconsole alone.
data "google_site_verification_token" "domain" {
  for_each = data.terraform_remote_state.cloudflare.outputs.zones

  type                = "INET_DOMAIN"
  identifier          = each.key
  verification_method = "DNS_TXT"
}

# The token, published at the zone's apex, where Google looks for it.
resource "cloudflare_dns_record" "domain_verification" {
  for_each = data.terraform_remote_state.cloudflare.outputs.zones

  name    = each.key
  zone_id = each.value
  type    = "TXT"
  content = "\"${data.google_site_verification_token.domain[each.key].token}\""
  ttl     = 1 # Automatic
}

# tofu-searchconsole's verified ownership of the domain. Google checks for the
# record when this is created, and the provider retries until the record is
# visible to it.
resource "google_site_verification_web_resource" "domain" {
  for_each = data.terraform_remote_state.cloudflare.outputs.zones

  verification_method = data.google_site_verification_token.domain[each.key].verification_method

  # Google refuses to delete a domain's verification while its record is
  # published, and OpenTofu would delete this before the record that it
  # depends on, so a domain that leaves is only dropped from state: once its
  # record is gone, Google's next check of it ends tofu-searchconsole's
  # ownership.
  deletion_policy = "ABANDON"

  site {
    type       = data.google_site_verification_token.domain[each.key].type
    identifier = data.google_site_verification_token.domain[each.key].identifier
  }

  depends_on = [cloudflare_dns_record.domain_verification]
}

# Parker's account, added to each domain's owners.
resource "google_site_verification_owner" "parker" {
  for_each = google_site_verification_web_resource.domain

  web_resource_id = each.value.id
  email           = local.owner_email
}
