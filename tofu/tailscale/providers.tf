# The provider authenticates with the tailnet's homelab API access token, which
# prepare.sh exports as TAILSCALE_API_KEY from this root's provider.sops.env,
# its only copy.
provider "tailscale" {
  tailnet = local.tailnet_id
}
