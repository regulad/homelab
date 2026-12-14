# The services forwards may name, other than the router's factory services,
# which factory_services, left unset, leaves as they are.
resource "cr1000_services" "this" {
  services = {
    Pelican = {
      description = ""
      ports = [
        { protocol = "tcp", source_ports = "45500-45599", destination_ports = "45500-45599" },
        { protocol = "udp", source_ports = "45500-45599", destination_ports = "45500-45599" },
      ]
    }
  }
}

# IPv4 port forwarding from the internet. The addresses are arawi's DHCP static
# mappings (its dhcp.xml.j2), except srtrelay's, which ansible-generated's
# group_vars declare.
resource "cr1000_port_forwards" "this" {
  rules = [
    { name = "Tailscale", protocol = "udp", ports = ["37112"], internal_address = "10.23.2.171", enabled = true },     # tailscalerouter
    { name = "HTTP", protocol = "tcp", ports = ["80"], internal_address = "10.23.2.31", enabled = true },              # ingress
    { name = "HTTPS", protocol = "both", ports = ["443"], internal_address = "10.23.2.31", enabled = true },           # ingress
    { name = "Pelican", protocol = "both", ports = ["45500-45599"], internal_address = "10.23.2.33", enabled = true }, # dodo
    { protocol = "tcp", ports = ["2022"], internal_address = "10.23.2.33", enabled = true },                           # dodo: Wings' SFTP
    { protocol = "tcp", ports = ["8080"], internal_address = "10.23.2.33", enabled = true },                           # dodo: Wings' API
    { protocol = "udp", ports = ["1337"], internal_address = local.homelab.lan_srtrelay.ipv4, enabled = true },        # srtrelay: SRT
  ]
}

# No port triggering and no static NAT.
resource "cr1000_port_triggers" "this" {
  rules = []
}

resource "cr1000_static_nat" "this" {
  rules = []
}
