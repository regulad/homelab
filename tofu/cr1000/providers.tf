# The CR1000B, the ISP's router, at its LAN address (lan_upstream_router in
# ansible-generated's group_vars/all.yml; it has no ULA). The provider verifies
# the router's certificate against Verizon's root CA under the name it carries,
# mynetworksettings.com, whatever address reaches it. The password comes from
# CR1000_PASSWORD, which sourcing prepare.sh exports.
provider "cr1000" {
  url = "https://${local.homelab.lan_upstream_router.ipv4}"
}
