# How the AirPort shares its connection, AirPort Utility's Network tab: it
# bridges its clients onto the LAN, where arawi gives them their addresses.
resource "airport_network" "this" {
  router_mode            = "bridge"
  access_control_enabled = false
  block_incoming_ipv6    = true
  allow_teredo           = false
  allow_incoming_ipsec   = true
  igmp_snooping          = false
}

# No IPv6 firewall entries.
resource "airport_ipv6_firewall" "this" {
  rules = []
}

# Timed access control, which applies only with access control on: the base
# station's own default, every client at any time.
resource "airport_timed_access" "this" {
  default_access_times = ["days=mtwtfss;t=0-0"]
  clients              = []
}
