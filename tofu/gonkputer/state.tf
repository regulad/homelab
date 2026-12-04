# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, under
# this root's own key, encrypted client-side with this root's own passphrase.
# pq: secrets.sops.json's state_encryption_passphrase was written after the move
# to post-quantum SOPS keys.
# The passphrase, which secrets.sops.json holds with no comment, being JSON:
# generated 2026-12-03, 48 characters of [A-Za-z0-9_-], from Python's
# secrets.token_urlsafe(36). The one before it, whose provenance is unknown, is
# previous_state_encryption_passphrase beside it, the fallback's.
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

terraform {
  # Credentials and the endpoint, which names the tenancy, come from the
  # environment that sourcing prepare.sh exports from tofu/shared/backend.sops.env.
  backend "s3" {
    bucket         = "homelab-tofu-state"
    key            = "gonkputer/terraform.tfstate"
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
    key_provider "pbkdf2" "gonkputer" {
      passphrase               = var.state_encryption_passphrase
      encrypted_metadata_alias = "gonkputer-2026-12-03"
    }

    method "aes_gcm" "gonkputer" {
      keys = key_provider.pbkdf2.gonkputer
    }

    # The passphrase before 2026-12-03, under which the state's earlier versions,
    # and the current one until an apply writes it again, are encrypted: the
    # state's and plans' fallback.
    key_provider "pbkdf2" "gonkputer_previous" {
      passphrase               = var.previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.gonkputer"
    }

    method "aes_gcm" "gonkputer_previous" {
      keys = key_provider.pbkdf2.gonkputer_previous
    }

    state {
      method   = method.aes_gcm.gonkputer
      enforced = true

      fallback {
        method = method.aes_gcm.gonkputer_previous
      }
    }

    plan {
      method   = method.aes_gcm.gonkputer
      enforced = true

      fallback {
        method = method.aes_gcm.gonkputer_previous
      }
    }

    # tofu/oracle's state, for oracle.tf. The key provider keeps tofu/oracle's name,
    # which its state's encryption metadata records.
    key_provider "pbkdf2" "oracle" {
      passphrase               = var.oracle_state_encryption_passphrase
      encrypted_metadata_alias = "oracle-2026-12-03"
    }

    method "aes_gcm" "oracle" {
      keys = key_provider.pbkdf2.oracle
    }

    # tofu/oracle's passphrase before 2026-12-03, for its state until its own apply
    # writes it again.
    key_provider "pbkdf2" "oracle_previous" {
      passphrase               = var.oracle_previous_state_encryption_passphrase
      encrypted_metadata_alias = "key_provider.pbkdf2.oracle"
    }

    method "aes_gcm" "oracle_previous" {
      keys = key_provider.pbkdf2.oracle_previous
    }

    remote_state_data_sources {
      remote_state_data_source "oracle" {
        method = method.aes_gcm.oracle

        fallback {
          method = method.aes_gcm.oracle_previous
        }
      }
    }
  }
}
