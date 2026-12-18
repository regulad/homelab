# tofu/oracle's own state passphrase, which prepare.sh reads from
# tofu/oracle/secrets.sops.json, to decrypt the outputs oracle.tf reads.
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

# pq: written after the move to post-quantum SOPS keys
# Generated 2026-12-18 on prodingus by proxmox-backup-client 4.2.15's `key
# create --kdf none`: PBS's JSON key file, holding a 32-byte key under no
# passphrase. Proxmox VE encrypts gonkputer's backups with it before they reach
# PBS, so without it none can be restored. From secrets.sops.json, which holds
# no comments.
variable "pbs_encryption_key" {
  type      = string
  sensitive = true
  nullable  = false
}
