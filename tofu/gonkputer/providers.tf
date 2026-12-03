# The API token comes from provider.sops.env (PROXMOX_VE_API_TOKEN), which
# sourcing prepare.sh exports. TLS verification stays on: the endpoint, the
# node's tailnet name on port 8006, which Tailscale Serve publishes, carries a
# Tailscale-managed certificate.
provider "proxmox" {
  endpoint = "https://${local.nodes.prodingus}:8006/"

  # Only snippet uploads use SSH: as root, through the operator's SSH agent
  # (SSH_AUTH_SOCK). The provider ignores ~/.ssh/config, so each node's address is explicit.
  ssh {
    agent    = true
    username = "root"
    # Calls under /nodes/{node}/ run as root@pam with a ticket minted on the node over
    # this SSH connection, for operations Proxmox reserves for root@pam itself (such as
    # USB passthrough by device ID). Everything else still uses the API token.
    root_ticket = true

    node {
      name    = "prodingus"
      address = local.nodes.prodingus
    }
  }
}
