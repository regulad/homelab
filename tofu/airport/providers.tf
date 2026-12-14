# The AirPort Extreme by the name arawi's DNS gives its static mapping
# (ansible-generated's dhcp.xml.j2), which resolves to its ULA and its IPv4
# address, lan_airport_extreme in ansible-generated's group_vars/all.yml. The
# provider tries the ULA first and falls back to IPv4 where there is no IPv6
# route, as from WSL. The password comes from AIRPORT_PASSWORD, which sourcing
# prepare.sh exports.
provider "airport" {
  host = "parkers-airport-extreme.regulad.internal"
}
