# The account tokens' values, by token, for the hosts that use them, which
# ansible-generated reads through the cloud.terraform.tf_output lookup.
output "dns_tokens" {
  value = {
    dodo          = cloudflare_account_token.dodo.value
    ingress_caddy = cloudflare_account_token.ingress_caddy.value
    ingress_ddns  = cloudflare_account_token.ingress_ddns.value
    mail_certbot  = cloudflare_account_token.mail_certbot.value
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
