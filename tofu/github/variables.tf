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

# tofu/tailscale's own state passphrase, which prepare.sh reads from
# tofu/tailscale/secrets.sops.yaml, to decrypt the outputs tailscale.tf reads.
variable "tailscale_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/tailscale's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "tailscale_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# tofu/azure's own state passphrase, which prepare.sh reads from
# tofu/azure/secrets.sops.yaml, to decrypt the outputs azure.tf reads.
variable "azure_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/azure's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "azure_previous_state_encryption_passphrase" {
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

# regulad's personal access tokens, issued by GitHub, each under its name there,
# terraform-<word>--<word>: classic tokens under pat, fine-grained ones under
# fine_grained. prepare.sh reads them from tofu/github-user/personal.sops.yaml,
# their only copy, as tofu/vercel does.
variable "github_pats" {
  type = object({
    pat          = map(string)
    fine_grained = map(string)
  })
  sensitive = true
  nullable  = false
}

# regubot's, likewise, which prepare.sh reads from
# tofu/github-user/bot.sops.yaml, their only copy.
variable "bot_github_pats" {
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

# Figma personal access tokens, issued by Figma, each under its name there,
# terraform-<user>--figma, which prepare.sh reads from
# tofu/figma/secrets.sops.yaml, their only copy.
variable "figma_pats" {
  type      = map(string)
  sensitive = true
  nullable  = false
}

# The other values the repositories' workflows use, issued by their services
# or made by hand, by repository.
variable "doppelganger" {
  type = object({
    sops_age_key = string
  })
  sensitive = true
  nullable  = false
}

variable "kodi_plugins" {
  type = object({
    sops_age_key = string
  })
  sensitive = true
  nullable  = false
}

variable "closecircuit" {
  type = object({
    sops_age_key = string
  })
  sensitive = true
  nullable  = false
}

variable "supir" {
  type = object({
    sops_age_key = string
  })
  sensitive = true
  nullable  = false
}
