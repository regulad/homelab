# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, under
# this root's own key, encrypted client-side with this root's own passphrase.
variable "state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false

  validation {
    condition     = length(var.state_encryption_passphrase) >= 32
    error_message = "Use the generated state passphrase from the encrypted inputs."
  }
}

# tofu/gcp's own state passphrase, which prepare.sh reads from
# tofu/gcp/secrets.sops.yaml, to decrypt the outputs gcp.tf reads.
variable "gcp_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/gcp's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "gcp_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# tofu/cloudflare's own state passphrase, which prepare.sh reads from
# tofu/cloudflare/secrets.sops.yaml, to decrypt the outputs cloudflare.tf reads.
variable "cloudflare_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/cloudflare's state, before 2026-12-03, which
# the fallback in state.tf decrypts it with until an apply writes it again.
variable "cloudflare_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket         = "homelab-tofu-state"
    key            = "searchconsole/terraform.tfstate"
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
    # The passphrase set on 2026-12-07. State under it stores its salt under this
    # alias. Never change it.
    key_provider "pbkdf2" "searchconsole" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "searchconsole-2026-12-07"
    }

    method "aes_gcm" "searchconsole" {
      keys = key_provider.pbkdf2.searchconsole
    }

    state {
      method   = method.aes_gcm.searchconsole
      enforced = true
    }

    plan {
      method   = method.aes_gcm.searchconsole
      enforced = true
    }

    # tofu/gcp's state, for gcp.tf. The key provider keeps tofu/gcp's name,
    # which its state's encryption metadata records.
    key_provider "pbkdf2" "gcp" {
      passphrase               = var.gcp_state_encryption_passphrase
      encrypted_metadata_alias = "gcp-2026-12-03"
    }

    method "aes_gcm" "gcp" {
      keys = key_provider.pbkdf2.gcp
    }

    # tofu/gcp's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "gcp_previous" {
      passphrase               = var.gcp_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.gcp"
    }

    method "aes_gcm" "gcp_previous" {
      keys = key_provider.pbkdf2.gcp_previous
    }

    # tofu/cloudflare's state, for cloudflare.tf, likewise under its own name.
    key_provider "pbkdf2" "cloudflare" {
      passphrase               = var.cloudflare_state_encryption_passphrase
      encrypted_metadata_alias = "cloudflare-2026-12-03"
    }

    method "aes_gcm" "cloudflare" {
      keys = key_provider.pbkdf2.cloudflare
    }

    # tofu/cloudflare's passphrase before 2026-12-03, for its state until its
    # own apply writes it again.
    key_provider "pbkdf2" "cloudflare_previous" {
      passphrase               = var.cloudflare_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.cloudflare"
    }

    method "aes_gcm" "cloudflare_previous" {
      keys = key_provider.pbkdf2.cloudflare_previous
    }

    remote_state_data_sources {
      remote_state_data_source "gcp" {
        method = method.aes_gcm.gcp

        fallback {
          method = method.aes_gcm.gcp_previous
        }
      }

      remote_state_data_source "cloudflare" {
        method = method.aes_gcm.cloudflare

        fallback {
          method = method.aes_gcm.cloudflare_previous
        }
      }
    }
  }
}
