locals {
  # The homelab's addresses, as ansible-generated declares them.
  homelab = yamldecode(file("${path.module}/../../ansible-generated/inventory/group_vars/all.yml"))

  # tailscalerouter, the tailnet's subnet router on the LAN: its reserved IPv4
  # address, arawi's DHCP static mapping for it (its dhcp.xml.j2), and its
  # link-local address, from its MAC.
  tailscalerouter = { ipv4 = "10.23.2.171", ipv6_link_local = "fe80::be24:11ff:fe53:2c15" }

  # The GUAs of the LAN hosts the pinholes admit: the router's current LAN
  # prefix, which Verizon delegates and rotates, with each host's EUI-64
  # interface ID, from its MAC. They follow the prefix when it changes.
  lan_gua = {
    for host, interface_id in {
      dodo            = "be24:11ff:fe0b:769e"
      ingress         = "be24:11ff:fe4a:25fa"
      tailscalerouter = "be24:11ff:fe53:2c15"
      srtrelay        = "be24:11ff:fefb:e5d0"
    } : host => cidrhost(cr1000_ipv6.this.current_lan_prefix, parseint(replace(interface_id, ":", ""), 16))
  }
}

module "shared" {
  source = "../shared"
}
