# The account tokens' values, by token, for what uses them: the hosts', which
# ansible-generated reads through the cloud.terraform.tf_output lookup, and
# tofu/searchconsole's.
output "dns_tokens" {
  value = {
    dodo          = cloudflare_account_token.dodo.value
    ingress_caddy = cloudflare_account_token.ingress_caddy.value
    ingress_ddns  = cloudflare_account_token.ingress_ddns.value
    mail_certbot  = cloudflare_account_token.mail_certbot.value
    searchconsole = cloudflare_account_token.searchconsole.value
    srtrelay_ddns = cloudflare_account_token.srtrelay_ddns.value
  }
  sensitive = true
}

# Every zone's ID, by name, for tofu/searchconsole, which publishes a record at
# each zone's apex.
output "zones" {
  value = local.zones
}

# Each zone's DKIM key that mail signs with (dkim.tf): its selector, the zone's
# last, and its private key as PKCS #8 PEM, for Rspamd.
output "dkim_keys" {
  value = {
    for zone, selectors in local.dkim_selectors : zone => {
      selector    = selectors[length(selectors) - 1]
      private_key = tls_private_key.dkim["${zone}/${selectors[length(selectors) - 1]}"].private_key_pem_pkcs8
    }
  }
  sensitive = true
}

# The git tunnel's token, which cloudflared on git.regulad.internal runs with.
data "cloudflare_zero_trust_tunnel_cloudflared_token" "git" {
  account_id = local.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.git.id
}

output "git_tunnel_token" {
  value     = data.cloudflare_zero_trust_tunnel_cloudflared_token.git.token
  sensitive = true
}
