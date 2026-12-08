# moved: every past address move, so old states and backups still plan cleanly.

# OpenClockInject was renamed ChronoTV on 2026-12-08.
moved {
  from = azuread_application.openclockinject
  to   = azuread_application.chronotv
}

moved {
  from = azuread_service_principal.openclockinject
  to   = azuread_service_principal.chronotv
}

moved {
  from = azuread_application_federated_identity_credential.openclockinject
  to   = azuread_application_federated_identity_credential.chronotv
}

moved {
  from = azurerm_role_assignment.openclockinject_signer
  to   = azurerm_role_assignment.chronotv_signer
}
