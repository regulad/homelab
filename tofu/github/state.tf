# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, one
# state per workspace under github/<workspace>/, encrypted client-side with
# this root's own passphrase, which both workspaces share. It holds every
# secret's value, as the provider has no write-only argument.
terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket = "homelab-tofu-state"
    # A workspace's state is <workspace_key_prefix>/<workspace>/<key>. The
    # default workspace, which nothing uses, would put its state at the key.
    key                  = "terraform.tfstate"
    workspace_key_prefix = "github"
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
    key_provider "pbkdf2" "github" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "github-2026-12-03"
    }

    method "aes_gcm" "github" {
      keys = key_provider.pbkdf2.github
    }

    # The passphrase before 2026-12-03, under which the state's earlier versions,
    # and the current one until an apply writes it again, are encrypted: the
    # state's and plans' fallback.
    key_provider "pbkdf2" "github_previous" {
      passphrase               = var.previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.github"
    }

    method "aes_gcm" "github_previous" {
      keys = key_provider.pbkdf2.github_previous
    }

    state {
      method   = method.aes_gcm.github
      enforced = true

      fallback {
        method = method.aes_gcm.github_previous
      }
    }

    plan {
      method   = method.aes_gcm.github
      enforced = true

      fallback {
        method = method.aes_gcm.github_previous
      }
    }

    # tofu/tailscale's state, for tailscale.tf. The key provider keeps
    # tofu/tailscale's name, which its state's encryption metadata records.
    key_provider "pbkdf2" "tailscale" {
      passphrase               = var.tailscale_state_encryption_passphrase
      encrypted_metadata_alias = "tailscale-2026-12-03"
    }

    method "aes_gcm" "tailscale" {
      keys = key_provider.pbkdf2.tailscale
    }

    # tofu/tailscale's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "tailscale_previous" {
      passphrase               = var.tailscale_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.tailscale"
    }

    method "aes_gcm" "tailscale_previous" {
      keys = key_provider.pbkdf2.tailscale_previous
    }

    # tofu/azure's state, for azure.tf, likewise under tofu/azure's name.
    key_provider "pbkdf2" "azure" {
      passphrase               = var.azure_state_encryption_passphrase
      encrypted_metadata_alias = "azure-2026-12-03"
    }

    method "aes_gcm" "azure" {
      keys = key_provider.pbkdf2.azure
    }

    # tofu/azure's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "azure_previous" {
      passphrase               = var.azure_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.azure"
    }

    method "aes_gcm" "azure_previous" {
      keys = key_provider.pbkdf2.azure_previous
    }

    # tofu/sentry's state, for sentry.tf, likewise under tofu/sentry's name.
    key_provider "pbkdf2" "sentry" {
      passphrase               = var.sentry_state_encryption_passphrase
      encrypted_metadata_alias = "sentry-2026-12-03"
    }

    method "aes_gcm" "sentry" {
      keys = key_provider.pbkdf2.sentry
    }

    # tofu/sentry's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "sentry_previous" {
      passphrase               = var.sentry_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.sentry"
    }

    method "aes_gcm" "sentry_previous" {
      keys = key_provider.pbkdf2.sentry_previous
    }

    remote_state_data_sources {
      remote_state_data_source "tailscale" {
        method = method.aes_gcm.tailscale

        fallback {
          method = method.aes_gcm.tailscale_previous
        }
      }

      remote_state_data_source "azure" {
        method = method.aes_gcm.azure

        fallback {
          method = method.aes_gcm.azure_previous
        }
      }

      remote_state_data_source "sentry" {
        method = method.aes_gcm.sentry

        fallback {
          method = method.aes_gcm.sentry_previous
        }
      }
    }
  }
}
