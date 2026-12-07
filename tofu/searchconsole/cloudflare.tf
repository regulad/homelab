# tofu/cloudflare's outputs: this root's DNS token, which providers.tf signs in
# with, and every zone's ID, by name, which domains.tf verifies. state.tf
# decrypts its state with tofu/cloudflare's passphrase.

# The same bucket and options as the backend in state.tf, under tofu/cloudflare's
# key.
data "terraform_remote_state" "cloudflare" {
  backend = "s3"

  config = {
    bucket         = "homelab-tofu-state"
    key            = "cloudflare/terraform.tfstate"
    region         = "us-ashburn-1"
    use_path_style = true

    skip_credentials_validation = true # No STS
    skip_region_validation      = true # Not an AWS region
    skip_requesting_account_id  = true # No IAM or STS
    skip_metadata_api_check     = true # No instance metadata
    skip_s3_checksum            = true # No flexible-checksum headers
  }
}
