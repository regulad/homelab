# Security & Firewall > General and SIP ALG: normal security for both
# families, set-top box traffic not let out, SIP ALG off.
resource "cr1000_firewall" "this" {
  ipv4_security_level          = "normal"
  ipv6_security_level          = "normal"
  outbound_set_top_box_traffic = false
  sip_alg                      = false
}

# UPnP, on, with old mappings cleaned up: LAN clients open their own forwards.
resource "cr1000_upnp" "this" {
  enabled           = true
  automatic_cleanup = true
}

# No DMZ host for either family.
resource "cr1000_dmz" "this" {
  ipv4_enabled = false
  ipv6_enabled = false
}

# What the firewall log records: the blocked attacks the page offers, but no
# accepted connections, blocked connections in general, remote administration
# attempts or connection states.
resource "cr1000_firewall_log" "this" {
  accepted_incoming              = false
  accepted_outgoing              = false
  blocked_all                    = false
  blocked_defragmentation_error  = true
  blocked_echo_chargen           = true
  blocked_fragments              = true
  blocked_icmp_flood             = true
  blocked_icmp_multicast         = true
  blocked_icmp_redirect          = true
  blocked_illegal_options        = true
  blocked_multicast_broadcast    = true
  blocked_syn_flood              = true
  blocked_udp_flood              = true
  blocked_winnuke                = true
  connection_states              = false
  remote_administration_attempts = false
}

# The tables that block or schedule LAN traffic, each kept empty: no access
# control rules or the network objects they would name, no schedules, and no
# parental controls. Verizon's app owns the router's parental controls
# (HNP_Enable), so cr1000_parental_controls refuses any change; it holds them
# at none.
resource "cr1000_access_controls" "this" {
  rules = []
}

resource "cr1000_network_objects" "this" {
  objects = {}
}

resource "cr1000_schedules" "this" {
  rules = {}
}

resource "cr1000_parental_controls" "this" {
  profiles = {}
}
