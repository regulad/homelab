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
