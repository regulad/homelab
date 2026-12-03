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

# The GitHub personal access tokens projects' environments take, under
# their names on GitHub, classic under pat and fine-grained under fine_grained,
# which prepare.sh reads from tofu/github-user/personal.sops.yaml, their only
# copy.
variable "github_pats" {
  type = object({
    pat          = map(string)
    fine_grained = map(string)
  })
  sensitive = true
  nullable  = false
}

# Sentry organization auth tokens, issued by Sentry, each under its name there,
# terraform-<repository>, which prepare.sh reads from
# tofu/sentry/org-tokens.sops.yaml, their only copy.
variable "sentry_auth_tokens" {
  type      = map(string)
  sensitive = true
  nullable  = false
}

# tofu/ga4's own state passphrase, which prepare.sh reads from
# tofu/ga4/secrets.sops.yaml, to decrypt the outputs ga4.tf reads.
variable "ga4_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/ga4's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "ga4_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# tofu/sentry's own state passphrase, which prepare.sh reads from
# tofu/sentry/secrets.sops.yaml, to decrypt the outputs sentry.tf reads.
variable "sentry_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/sentry's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "sentry_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}
