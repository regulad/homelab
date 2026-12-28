# System settings: authentik's defaults, which the provider's defaults match,
# except for the flags, and its base URL. Its update leaves the setting the
# provider cannot express, impersonation_require_reason, as it is (versions.tf),
# and so does authentik with its system flags, such as setup, which its API
# neither returns nor lets a client change.
resource "authentik_system_settings" "settings" {
  # Where authentik is served, which it requires to be set.
  base_url = local.authentik_url

  # authentik's own defaults, which the tenant stores none of. The provider's
  # default turns core_default_app_access off.
  flags = jsonencode({
    # An application with no policy bound can be accessed by every user.
    core_default_app_access                = true
    enterprise_audit_include_expanded_diff = false
    flows_continuous_login                 = false
    rbac_custom_permissions                = false
  })

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}
