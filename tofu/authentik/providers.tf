locals {
  # authentik's address, through Caddy on ingress.
  authentik_url = "https://authentik.regulad.xyz"
}

# OpenTofu signs in as homelab-tofu, a service account in the superuser group
# authentik Admins, through Caddy on ingress. ansible-generated's homelab-tofu
# blueprint defines the account and its token, tofu/gonkputer's
# authentik_tofu_token output, which gonkputer.tf reads from its state.
provider "authentik" {
  url   = local.authentik_url
  token = data.terraform_remote_state.gonkputer.outputs.authentik_tofu_token
}
