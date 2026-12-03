# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, one
# state per workspace under github-user/<workspace>/, encrypted client-side
# with this root's own passphrase, which both workspaces share.
terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket = "homelab-tofu-state"
    # A workspace's state is <workspace_key_prefix>/<workspace>/<key>. The
    # default workspace, which nothing uses, would put its state at the key.
    key                  = "terraform.tfstate"
    workspace_key_prefix = "github-user"
    region               = "us-ashburn-1"
    use_path_style       = true
    use_lockfile         = true

    skip_credentials_validation = true # No STS
    skip_region_validation      = true # Not an AWS region
    skip_requesting_account_id  = true # No IAM or STS
    skip_metadata_api_check     = true # No instance metadata
    skip_s3_checksum            = true # No flexible-checksum headers
  }

  encryption {
    # The passphrase set on 2026-12-03. State under it stores its salt under this
    # alias, apart from the previous passphrase's. Never change it.
    key_provider "pbkdf2" "github_user" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "github-user-2026-12-03"
    }

    method "aes_gcm" "github_user" {
      keys = key_provider.pbkdf2.github_user
    }

    # The passphrase before 2026-12-03, under which the state's earlier versions,
    # and the current one until an apply writes it again, are encrypted: the
    # state's and plans' fallback.
    key_provider "pbkdf2" "github_user_previous" {
      passphrase               = var.previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.github_user"
    }

    method "aes_gcm" "github_user_previous" {
      keys = key_provider.pbkdf2.github_user_previous
    }

    state {
      method   = method.aes_gcm.github_user
      enforced = true

      fallback {
        method = method.aes_gcm.github_user_previous
      }
    }

    plan {
      method   = method.aes_gcm.github_user
      enforced = true

      fallback {
        method = method.aes_gcm.github_user_previous
      }
    }
  }
}
