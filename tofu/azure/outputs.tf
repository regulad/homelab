# The client IDs of the directory's applications, by slug: the one source for
# the roots and hosts that name an Entra client. A client ID is public.
output "oauth_client_ids" {
  value = merge(
    {
      homelab-tofu   = azuread_application.homelab_tofu.client_id
      regulad-rclone = azuread_application.regulad_rclone.client_id
    },
    { for environment, application in azuread_application.warlock : "warlock-${environment}" => application.client_id },
    { for environment, application in azuread_application.koala : "koala-${environment}" => application.client_id },
    { for environment, application in azuread_application.chronotv : "chronotv-${environment}" => application.client_id },
    { for environment, application in azuread_application.beamdump : "beamdump-${environment}" => application.client_id },
    { for environment, application in azuread_application.srtrelay_sync_frontend : "srtrelay-sync-frontend-${environment}" => application.client_id },
    { for environment, application in azuread_application._30rock : "30rock-${environment}" => application.client_id },
    { for environment, application in azuread_application.winget_regulad : "winget-regulad-${environment}" => application.client_id },
  )

  # The providers sign in as homelab-tofu before any state can be read, so its
  # client ID is also a literal in locals.tf; it must be this application's.
  precondition {
    condition     = local.client_id == azuread_application.homelab_tofu.client_id
    error_message = "locals.tf's client_id must be homelab-tofu's client ID."
  }
}

# The directory and subscription that a workflow's azure/login signs in to.
output "tenant_id" {
  value = local.tenant_id
}

output "subscription_id" {
  value = data.azurerm_subscription.this.subscription_id
}

# What a workflow signs with: the signing account's endpoint and name, and its
# certificate profiles' names, by profile type.
output "artifact_signing" {
  value = {
    endpoint = azurerm_trusted_signing_account.regulad.account_uri
    account  = azurerm_trusted_signing_account.regulad.name
    profiles = local.artifact_signing_profiles
  }
}

# Warlock's GitHub environments, each with the certificate profile its runs sign
# with; each signs in as oauth_client_ids' warlock-<environment>.
output "warlock_profiles" {
  value = local.warlock_profiles
}

# Koala's, likewise; each signs in as oauth_client_ids' koala-<environment>.
output "koala_profiles" {
  value = local.koala_profiles
}

# ChronoTV's, likewise; each signs in as oauth_client_ids'
# chronotv-<environment>.
output "chronotv_profiles" {
  value = local.chronotv_profiles
}

# beamdump's, likewise; each signs in as oauth_client_ids'
# beamdump-<environment>.
output "beamdump_profiles" {
  value = local.beamdump_profiles
}

# srtrelay-sync-frontend's, likewise; each signs in as oauth_client_ids'
# srtrelay-sync-frontend-<environment>.
output "srtrelay_sync_frontend_profiles" {
  value = local.srtrelay_sync_frontend_profiles
}

# 30rock's, likewise; each signs in as oauth_client_ids' 30rock-<environment>.
output "_30rock_profiles" {
  value = local._30rock_profiles
}

# winget-regulad's, likewise; each signs in as oauth_client_ids'
# winget-regulad-<environment>.
output "winget_regulad_profiles" {
  value = local.winget_regulad_profiles
}
