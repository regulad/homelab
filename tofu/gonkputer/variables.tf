variable "lan_ipv6_cidr" {
  description = "The LAN's (VLAN 1's) GUA /64, which the ISP's router advertises."
  type        = string
  sensitive   = true
  nullable    = false
}

# tofu/oracle's own state passphrase, which prepare.sh reads from
# tofu/oracle/secrets.sops.json, to decrypt the outputs oracle.tf reads.
variable "oracle_state_encryption_passphrase" {
  type      = string
  sensitive = true
  nullable  = false
}
