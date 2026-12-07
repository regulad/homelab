# OpenTofu works as tofu-searchconsole, tofu/gcp's service account. Google
# holds only the public half of its key, so the key file Google would hand out
# is assembled here from tofu/gcp's tofu_searchconsole output (gcp.tf): the
# address, the key's ID and the private key, which tofu/gcp generates. The
# Site Verification API takes only its own scope, which the provider's default
# scopes leave out.
provider "google" {
  credentials = jsonencode({
    type           = "service_account"
    client_email   = data.terraform_remote_state.gcp.outputs.tofu_searchconsole.email
    private_key_id = data.terraform_remote_state.gcp.outputs.tofu_searchconsole.key_id
    private_key    = data.terraform_remote_state.gcp.outputs.tofu_searchconsole.private_key
    token_uri      = "https://oauth2.googleapis.com/token"
  })
  scopes = ["https://www.googleapis.com/auth/siteverification"]
}

# The verification records are published with the token tofu/cloudflare issues
# for this root (cloudflare.tf), DNS Write on every zone.
provider "cloudflare" {
  api_token = data.terraform_remote_state.cloudflare.outputs.dns_tokens.searchconsole
}
