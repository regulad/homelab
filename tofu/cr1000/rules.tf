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
# group_vars declare, and tailscalerouter's, in locals.tf.
resource "cr1000_port_forwards" "this" {
  rules = [
    { name = "Tailscale", protocol = "udp", ports = ["37112"], internal_address = local.tailscalerouter.ipv4, enabled = true },
    { name = "HTTP", protocol = "tcp", ports = ["80"], internal_address = "10.23.2.31", enabled = true },                                           # ingress
    { name = "HTTPS", protocol = "both", ports = ["443"], internal_address = "10.23.2.31", enabled = true },                                        # ingress
    { name = "Pelican", protocol = "both", ports = ["45500-45599"], internal_address = "10.23.2.33", enabled = true },                              # dodo
    { protocol = "tcp", ports = ["2022"], internal_address = "10.23.2.33", enabled = true },                                                        # dodo: Wings' SFTP
    { protocol = "tcp", ports = ["8080"], internal_address = "10.23.2.33", enabled = true },                                                        # dodo: Wings' API
    { protocol = "udp", ports = [tostring(local.homelab.srtrelay_ports.srt)], internal_address = local.homelab.lan_srtrelay.ipv4, enabled = true }, # srtrelay: SRT
    { protocol = "tcp", ports = [tostring(local.homelab.srtrelay_ports.api)], internal_address = local.homelab.lan_srtrelay.ipv4, enabled = true }, # srtrelay's API
  ]
}

# IPv6 pinholes from the internet, the IPv4 forwards' counterparts, each to a
# host by the LAN's subnet ID and the host's interface ID (locals.tf).
resource "cr1000_pinholes" "this" {
  rules = [
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.dodo, protocol = "tcp", ports = ["2022"], enabled = true },         # Wings SFTP
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.dodo, protocol = "tcp", ports = ["8080"], enabled = true },         # Wings API
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.dodo, protocol = "both", ports = ["45510-45599"], enabled = true }, # Pelican
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.ingress, protocol = "tcp", ports = ["80"], enabled = true },
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.ingress, protocol = "both", ports = ["443"], enabled = true },
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.tailscalerouter, protocol = "udp", ports = ["37112"], enabled = true },                             # Tailscale
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.srtrelay, protocol = "udp", ports = [tostring(local.homelab.srtrelay_ports.srt)], enabled = true }, # SRT
    { internal_subnet_id = cr1000_ipv6.this.subnet_id, internal_interface_id = local.lan_interface_ids.srtrelay, protocol = "tcp", ports = [tostring(local.homelab.srtrelay_ports.api)], enabled = true }, # srtrelay's API
  ]
}

# No port triggering and no static NAT.
resource "cr1000_port_triggers" "this" {
  rules = []
}

resource "cr1000_static_nat" "this" {
  rules = []
}
