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

# The previous passphrase of this root's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# tofu/gonkputer's own state passphrase, which prepare.sh reads from
# tofu/gonkputer/secrets.sops.json, to decrypt the outputs gonkputer.tf reads.
variable "gonkputer_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/gonkputer's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "gonkputer_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket         = "homelab-tofu-state"
    key            = "authentik/terraform.tfstate"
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
    key_provider "pbkdf2" "authentik" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "authentik-2026-12-03"
    }

    method "aes_gcm" "authentik" {
      keys = key_provider.pbkdf2.authentik
    }

    # The passphrase before 2026-12-03, under which the state's earlier versions,
    # and the current one until an apply writes it again, are encrypted: the
    # state's and plans' fallback.
    key_provider "pbkdf2" "authentik_previous" {
      passphrase               = var.previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.authentik"
    }

    method "aes_gcm" "authentik_previous" {
      keys = key_provider.pbkdf2.authentik_previous
    }

    state {
      method   = method.aes_gcm.authentik
      enforced = true

      fallback {
        method = method.aes_gcm.authentik_previous
      }
    }

    plan {
      method   = method.aes_gcm.authentik
      enforced = true

      fallback {
        method = method.aes_gcm.authentik_previous
      }
    }

    # tofu/gonkputer's state, for gonkputer.tf. The key provider keeps
    # tofu/gonkputer's name, which its state's encryption metadata records.
    key_provider "pbkdf2" "gonkputer" {
      passphrase               = var.gonkputer_state_encryption_passphrase
      encrypted_metadata_alias = "gonkputer-2026-12-03"
    }

    method "aes_gcm" "gonkputer" {
      keys = key_provider.pbkdf2.gonkputer
    }

    # tofu/gonkputer's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "gonkputer_previous" {
      passphrase               = var.gonkputer_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.gonkputer"
    }

    method "aes_gcm" "gonkputer_previous" {
      keys = key_provider.pbkdf2.gonkputer_previous
    }

    remote_state_data_sources {
      remote_state_data_source "gonkputer" {
        method = method.aes_gcm.gonkputer

        fallback {
          method = method.aes_gcm.gonkputer_previous
        }
      }
    }
  }
}
