# The router's own DNS: the records arawi's resolver leaves to it (its
# dhcp.xml.j2), and DNS rebind protection off, with no exceptions.
resource "cr1000_dns" "this" {
  records = [
    { host_name = "freeipa", address = "10.23.2.32" },
    { host_name = "freeipa.regulad-verizon-livingston.internal", address = "10.23.2.32" },
  ]
  rebind_protection = false
  rebind_exceptions = []
}

# No dynamic DNS.
resource "cr1000_dynamic_dns" "this" {
  entries = {}
}

# The router's DHCP server, off: arawi serves the LAN's DHCP. The pool it came
# with stays recorded, unused.
resource "cr1000_dhcp" "this" {
  enabled       = false
  start_address = "10.23.1.2"
  end_address   = "10.23.1.254"
  wins_server   = "0.0.0.0"
  lease_minutes = 1440
}

# No reservations, the DHCP server being off.
resource "cr1000_dhcp_reservations" "this" {
  reservations = []
}

# Static routes: the tailnet's ranges (tofu/shared) and the wahlecloud VCN's
# services subnet (tofu/oracle) through tailscalerouter, and the LAN's ULA /64
# through arawi, which serves it. IGMP snooping on every interface.
resource "cr1000_routing" "this" {
  ipv4_routes = [
    { destination = data.terraform_remote_state.oracle.outputs.tailnet.services.ipv4, gateway = local.tailscalerouter.ipv4, metric = 1 },
    { destination = module.shared.tailscale_cidrs.ipv4, gateway = local.tailscalerouter.ipv4, metric = 1 },
  ]
  ipv6_routes = [
    { destination = data.terraform_remote_state.oracle.outputs.tailnet.services.ipv6, gateway = local.tailscalerouter.ipv6_link_local, metric = 1 },
    { destination = module.shared.tailscale_cidrs.ipv6, gateway = local.tailscalerouter.ipv6_link_local, metric = 1 },
    { destination = cidrsubnet("${local.homelab.lan_arawi.ipv6}/64", 0, 0), gateway = local.homelab.lan_arawi.ipv6_link_local, metric = 1 },
  ]
  igmp_interfaces = ["ethernet", "moca", "wifi_2_4ghz", "wifi_5ghz", "wifi_6ghz"]
}
