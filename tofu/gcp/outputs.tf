locals {
  # Every project's OAuth clients, by project ID, then by slug. Each project
  # file declares its own; a project with none is left out.
  oauth_clients = {
    (google_project.doppelganger.project_id) = {
      number  = google_project.doppelganger.number
      clients = local.doppelganger_oauth_clients
    }
    (google_project.regulad_rclone.project_id) = {
      number  = google_project.regulad_rclone.number
      clients = local.regulad_rclone_oauth_clients
    }
  }
}

# The OAuth client IDs of every project, by project ID, then by slug: the one
# source for the roots and hosts that name a client, such as tofu/supabase.
# A client ID is public, as browsers send it at sign-in.
output "oauth_client_ids" {
  value = { for project, p in local.oauth_clients : project => p.clients }

  # A Google client ID begins with its project's number, so a client declared
  # in the wrong project fails here.
  precondition {
    condition = alltrue(flatten([
      for p in values(local.oauth_clients) : [
        for id in values(p.clients) : startswith(id, "${p.number}-")
      ]
    ]))
    error_message = "Every OAuth client ID must begin with its project's number."
  }
}

# tofu-analytics's address, the ID Google gave its uploaded key, and the key's
# private half as PKCS #8 PEM, as Google's key files carry it, which tofu/ga4
# builds its credentials from.
output "tofu_analytics" {
  value = {
    email       = google_service_account.tofu_analytics.email
    key_id      = element(split("/", google_service_account_key.tofu_analytics.name), 5)
    private_key = tls_private_key.tofu_analytics.private_key_pem_pkcs8
  }
  sensitive = true
}

# tofu-searchconsole's address, its key's ID and the key's private half, as
# tofu_analytics gives tofu-analytics's, which tofu/searchconsole builds its
# credentials from.
output "tofu_searchconsole" {
  value = {
    email       = google_service_account.tofu_searchconsole.email
    key_id      = element(split("/", google_service_account_key.tofu_searchconsole.name), 5)
    private_key = tls_private_key.tofu_searchconsole.private_key_pem_pkcs8
  }
  sensitive = true
}

# analytics-mcp's address, the ID Google gave its uploaded key, and when the
# key expires, for the key file regulad/dotfiles keeps.
output "analytics_mcp" {
  value = {
    email        = google_service_account.analytics_mcp.email
    key_id       = element(split("/", google_service_account_key.analytics_mcp.name), 5)
    valid_before = google_service_account_key.analytics_mcp.valid_before
  }
}

# The Developer Knowledge MCP server's API key, which Parker copies into the
# Bitwarden item dotfiles reads: never printed here.
output "developer_knowledge_api_key" {
  value     = google_apikeys_key.developer_knowledge.key_string
  sensitive = true
}

# The reCAPTCHA Enterprise site keys, by the site that shows them: a key's
# resource name is its site key, which browsers see. Synapse on matrix reads
# matrix's.
output "recaptcha_site_keys" {
  value = {
    matrix = google_recaptcha_enterprise_key.matrix.name
  }
}
