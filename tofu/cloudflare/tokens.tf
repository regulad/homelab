# The account's API tokens, one per task (AGENTS.md's Keys per task). Cloudflare
# returns a token's value only when it is created, which is when state records
# it; outputs.tf passes each to its host. Replacing one (tofu apply -replace)
# rotates it.
#
# Not here: homelab-tofu, the token this root signs in with (provider.sops.env).
# It is created by hand, as svc-tofu-state's key is, so that no apply can change
# or revoke the access the apply runs with.

locals {
  # Cloudflare's permission groups, keyed by exact name.
  permission_group_ids = {
    "DNS Write" = "4755a26eedb94da69e1066d98aa820be"
  }

  # DNS Write on regulad.xyz alone, which each host's own records are in.
  regulad_xyz_dns_write = [
    {
      effect            = "allow"
      permission_groups = [{ id = local.permission_group_ids["DNS Write"] }]
      resources         = jsonencode({ "com.cloudflare.api.account.zone.${cloudflare_zone.regulad_xyz.id}" = "*" })
    },
  ]
}

# Caddy on ingress solves its ACME DNS-01 challenges with this token.
resource "cloudflare_account_token" "ingress_caddy" {
  name       = "Edit zone DNS"
  account_id = local.account_id
  policies   = local.regulad_xyz_dns_write
}

# cloudflare-ddns on ingress keeps ingress.regulad.xyz's records on its
# addresses with this token.
resource "cloudflare_account_token" "ingress_ddns" {
  name       = "ingress DDNS"
  account_id = local.account_id
  policies   = local.regulad_xyz_dns_write
}

# cloudflare-ddns on srtrelay keeps srtrelay.regulad.xyz's records on its
# addresses with this token.
resource "cloudflare_account_token" "srtrelay_ddns" {
  name       = "srtrelay DDNS"
  account_id = local.account_id
  policies   = local.regulad_xyz_dns_write
}

# certbot on dodo renews dodo.regulad.xyz's certificate by DNS-01, and
# cloudflare-ddns there keeps that name's records on its addresses, with this
# token.
resource "cloudflare_account_token" "dodo" {
  name       = "dodo DNS"
  account_id = local.account_id
  policies   = local.regulad_xyz_dns_write
}

# tofu/searchconsole publishes tofu-searchconsole's Google site verification
# records, one at each zone's apex, with this token.
resource "cloudflare_account_token" "searchconsole" {
  name       = "searchconsole DNS"
  account_id = local.account_id

  policies = [
    {
      effect            = "allow"
      permission_groups = [{ id = local.permission_group_ids["DNS Write"] }]
      resources = jsonencode({
        for id in values(local.zones) : "com.cloudflare.api.account.zone.${id}" => "*"
      })
    },
  ]
}

# certbot on mail renews docker-mailserver's certificate by DNS-01 with this
# token.
resource "cloudflare_account_token" "mail_certbot" {
  name       = "mailk"
  account_id = local.account_id

  policies = [
    {
      effect            = "allow"
      permission_groups = [{ id = local.permission_group_ids["DNS Write"] }]
      resources = jsonencode({
        "com.cloudflare.api.account.zone.${cloudflare_zone.nefumllc_com.id}" = "*"
        "com.cloudflare.api.account.zone.${cloudflare_zone.regulad_xyz.id}"  = "*"
      })
    },
  ]
}
