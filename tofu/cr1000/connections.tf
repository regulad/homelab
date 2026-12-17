# The LAN, 10.23.0.0/20, with the router at lan_upstream_router; routing, not
# bridge mode.
resource "cr1000_lan" "this" {
  ip_address  = local.homelab.lan_upstream_router.ipv4
  subnet_mask = "255.255.240.0"
  mtu_mode    = "automatic"
  bridge_mode = false
}

# The WAN: IPv4 and DNS by DHCP, the router's own MAC, and the Internet
# Connection Firewall on for both families.
resource "cr1000_wan" "this" {
  mtu_mode                     = "automatic"
  ipv4_mode                    = "dhcp"
  subnet_mask_override_enabled = false
  dns_mode                     = "automatic"
  firewall_enabled             = true
  mac_address                  = "1C:F4:3F:14:4B:ED"
}

# The Ethernet ports, each negotiating its own speed.
resource "cr1000_ethernet" "this" {
  mtu_mode            = "automatic"
  wan_port_speed      = "auto"
  lan_10ge_port_speed = "auto"
  lan_port_1_speed    = "auto"
  lan_port_2_speed    = "auto"
}

# The coax (MoCA) LAN, without privacy.
resource "cr1000_coax" "this" {
  mtu_mode        = "automatic"
  privacy_enabled = false
}

# IPv6 by DHCPv6 prefix delegation, the LAN stateless (SLAAC) on subnet 00,
# whose router advertisements give the LAN its GUAs, beside arawi's LAN2, which
# advertises the ULA there at a higher priority, and ICMPv6 echo from the WAN
# to LAN hosts' GUAs refused.
resource "cr1000_ipv6" "this" {
  enabled                               = true
  wan_mode                              = "dhcpv6_pd"
  dns_mode                              = "automatic"
  lan_mode                              = "stateless"
  subnet_id                             = "00"
  router_advertisement_lifetime_minutes = 15
  allow_wan_echo_requests               = false
}
