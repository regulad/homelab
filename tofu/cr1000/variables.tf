# tofu/oracle's state passphrase, which oracle.tf decrypts its outputs with.
variable "oracle_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}

# The previous passphrase of tofu/oracle's state, before 2026-12-03, which the
# fallback in state.tf decrypts it with until an apply writes it again.
variable "oracle_previous_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}
