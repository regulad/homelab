# The federated identities' client IDs, by repository, which tofu/github sets
# as each repository's TS_OAUTH_ID. OAuth client IDs are no secret.
output "oauth_client_ids" {
  value = {
    doppelganger = tailscale_federated_identity.doppelganger.id
    kodi_plugins = tailscale_federated_identity.kodi_plugins.id
    peppercord   = tailscale_federated_identity.peppercord.id
  }
}

# The tailscale role's OAuth client, its ID and secret, which both Ansible
# stages read through the cloud.terraform.tf_output lookup
# (oauth-client-ansible.tf).
output "ansible_oauth_client" {
  value = {
    id     = tailscale_oauth_client.ansible.id
    secret = tailscale_oauth_client.ansible.key
  }
  sensitive = true
}

# Each identity's audience, which a run requests its identity token for.
output "audiences" {
  value = {
    doppelganger = tailscale_federated_identity.doppelganger.audience
    kodi_plugins = tailscale_federated_identity.kodi_plugins.audience
    peppercord   = tailscale_federated_identity.peppercord.audience
  }
}
