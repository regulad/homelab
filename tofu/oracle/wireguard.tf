# wireguard: a preshared key for each of bailout's WireGuard tunnels with
# arawi, which WireGuard mixes into each handshake, so its traffic stays
# confidential even to an attacker who can derive the peers' Curve25519 keys
# from their public halves, as a quantum computer could. Their keypairs are
# legacy and stay. The tunnels are bailout_wireguard_tunnels in
# ansible-generated's host_vars, by bailout's interface; bailout's wg-quick
# files and arawi's wireguard.xml.j2 both read the bailout_wireguard_psks
# output. Replacing one rotates it: apply, then site.yml --tags
# host_files,pfsense limited to bailout and arawi.regulad.internal, in one run,
# so both ends change together.
resource "random_bytes" "bailout_wireguard_psk" {
  for_each = toset(keys(yamldecode(file("${path.module}/../../ansible-generated/inventory/host_vars/bailout/main.yml")).bailout_wireguard_tunnels))

  length = 32
}

output "bailout_wireguard_psks" {
  value     = { for interface, psk in random_bytes.bailout_wireguard_psk : interface => psk.base64 }
  sensitive = true
}
