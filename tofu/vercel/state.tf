# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, under
# this root's own key, encrypted client-side with this root's own passphrase.
# It holds the environment variables' values, as the provider keeps them there.
terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket         = "homelab-tofu-state"
    key            = "vercel/terraform.tfstate"
    region         = "us-ashburn-1"
    use_path_style = true
    use_lockfile   = true

    skip_credentials_validation = true # No STS
    skip_region_validation      = true # Not an AWS region
    skip_requesting_account_id  = true # No IAM or STS
    skip_metadata_api_check     = true # No instance metadata
    skip_s3_checksum            = true # No flexible-checksum headers
  }

  encryption {
    # The passphrase set on 2026-12-03. State under it stores its salt under this
    # alias, apart from the previous passphrase's. Never change it.
    key_provider "pbkdf2" "vercel" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "vercel-2026-12-03"
    }

    method "aes_gcm" "vercel" {
      keys = key_provider.pbkdf2.vercel
    }

    # The passphrase before 2026-12-03, under which the state's earlier versions,
    # and the current one until an apply writes it again, are encrypted: the
    # state's and plans' fallback.
    key_provider "pbkdf2" "vercel_previous" {
      passphrase               = var.previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.vercel"
    }

    method "aes_gcm" "vercel_previous" {
      keys = key_provider.pbkdf2.vercel_previous
    }

    state {
      method   = method.aes_gcm.vercel
      enforced = true

      fallback {
        method = method.aes_gcm.vercel_previous
      }
    }

    plan {
      method   = method.aes_gcm.vercel
      enforced = true

      fallback {
        method = method.aes_gcm.vercel_previous
      }
    }

    # tofu/ga4's state, for ga4.tf. The key provider keeps tofu/ga4's name,
    # which its state's encryption metadata records.
    key_provider "pbkdf2" "ga4" {
      passphrase               = var.ga4_state_encryption_passphrase
      encrypted_metadata_alias = "ga4-2026-12-03"
    }

    method "aes_gcm" "ga4" {
      keys = key_provider.pbkdf2.ga4
    }

    # tofu/ga4's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "ga4_previous" {
      passphrase               = var.ga4_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.ga4"
    }

    method "aes_gcm" "ga4_previous" {
      keys = key_provider.pbkdf2.ga4_previous
    }

    # tofu/sentry's state, for sentry.tf, likewise.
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
      remote_state_data_source "ga4" {
        method = method.aes_gcm.ga4

        fallback {
          method = method.aes_gcm.ga4_previous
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
