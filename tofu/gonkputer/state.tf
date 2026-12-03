# tflint-ignore-file: terraform_required_version  # OpenTofu's version is versions.tf's language block.
# State lives in the homelab-tofu-state bucket that tofu/oracle manages, under
# this root's own key, encrypted client-side with this root's own passphrase.
# The passphrase's provenance is unknown: secrets.sops.json, being JSON, holds
# no comment, and none was recorded elsewhere.
# FIXME(#10): rotate it to a generated passphrase whose provenance is recorded, as
# Basic Memory's areas/homelab-history/2026-11-04.backblaze-s-state-passphrase-is-rotated-and-every-state-version-re-encrypted.md
# describes for tofu/backblaze. Revisit when the next rotation is scheduled.
variable "state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false

  validation {
    condition     = length(var.state_encryption_passphrase) >= 32
    error_message = "Use the generated state passphrase from the encrypted inputs."
  }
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
    key_provider "pbkdf2" "gonkputer" {
      passphrase = var.state_encryption_passphrase
    }

    method "aes_gcm" "gonkputer" {
      keys = key_provider.pbkdf2.gonkputer
    }

    state {
      method   = method.aes_gcm.gonkputer
      enforced = true
    }

    plan {
      method   = method.aes_gcm.gonkputer
      enforced = true
    }

    # tofu/oracle's state, for oracle.tf. The key provider keeps tofu/oracle's name,
    # which its state's encryption metadata records.
    key_provider "pbkdf2" "oracle" {
      passphrase = var.oracle_state_encryption_passphrase
    }

    method "aes_gcm" "oracle" {
      keys = key_provider.pbkdf2.oracle
    }

    remote_state_data_sources {
      remote_state_data_source "oracle" {
        method = method.aes_gcm.oracle
      }
    }
  }
}
