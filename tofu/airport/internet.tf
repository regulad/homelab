# How the AirPort's WAN port connects, AirPort Utility's Internet tab: by DHCP
# from arawi, which reserves 10.23.2.37 for it, with IPv6 configured
# automatically.
resource "airport_internet" "this" {
  connect_using           = "dhcp"
  ethernet_wan_port       = "automatic"
  ipv6_configure          = "automatically"
  ipv6_mode               = "router" # AirPort Utility's Native, with IPv6 Connection Sharing on
  global_hostname_enabled = false
}
