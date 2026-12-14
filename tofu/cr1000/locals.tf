locals {
  # The homelab's addresses, as ansible-generated declares them.
  homelab = yamldecode(file("${path.module}/../../ansible-generated/inventory/group_vars/all.yml"))

  # tailscalerouter, the tailnet's subnet router on the LAN: its reserved IPv4
  # address, arawi's DHCP static mapping for it (its dhcp.xml.j2), and its
  # link-local address, from its MAC.
  tailscalerouter = { ipv4 = "10.23.2.171", ipv6_link_local = "fe80::be24:11ff:fe53:2c15" }

  # The interface IDs of the LAN hosts the pinholes admit, their EUI-64s,
  # from their MACs. The provider composes each with the router's delegated
  # prefix, which Verizon rotates, and the LAN's subnet ID at each apply.
  lan_interface_ids = {
    dodo            = "be24:11ff:fe0b:769e"
    ingress         = "be24:11ff:fe4a:25fa"
    tailscalerouter = "be24:11ff:fe53:2c15"
    srtrelay        = "be24:11ff:fefb:e5d0"
  }
}

module "shared" {
  source = "../shared"
}
