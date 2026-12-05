# uptime: Gatus's application, the OAuth2 provider its dashboard signs in
# through, and the binding that admits regulad alone.

resource "authentik_application" "uptime" {
  name              = "Uptime"
  slug              = "uptime"
  protocol_provider = authentik_provider_oauth2.uptime.id
  meta_launch_url   = "https://uptime.regulad.xyz"
}

# Gatus's client: it signs a user in with the authorization code flow, asking
# for the openid scope alone. authentik generates the client secret, which
# outputs.tf passes to ansible-generated.
resource "authentik_provider_oauth2" "uptime" {
  name               = "Provider for Uptime"
  client_id          = "uptime"
  authorization_flow = data.authentik_flow.default_provider_authorization_explicit_consent.id
  invalidation_flow  = data.authentik_flow.default_provider_invalidation_flow.id
  signing_key        = data.authentik_certificate_key_pair.self_signed.id
  property_mappings  = data.authentik_property_mapping_provider_scope.openid.ids
  grant_types        = ["authorization_code"]

  allowed_redirect_uris = [
    { matching_mode = "strict", redirect_uri_type = "authorization", url = "https://uptime.regulad.xyz/authorization-code/callback" },
  ]
}

# The application admits regulad alone (application-immich.tf's user).
resource "authentik_policy_binding" "uptime_user_regulad" {
  target = authentik_application.uptime.uuid
  user   = data.authentik_user.regulad.pk
  order  = 0
}
