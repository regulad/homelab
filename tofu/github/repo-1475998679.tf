# Repository 1475998679, named brand when written: the Figma token its export workflow reads the brand file with.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1475998679 = local.personal ? jsondecode(data.github_rest_api.repository_1475998679.body).name : ""
  repository_1475998679_actions_secrets = {
    FIGMA_TOKEN = var.figma_pats["terraform-brand--figma"]
  }
}

data "github_rest_api" "repository_1475998679" {
  endpoint = "repositories/1475998679"

  lifecycle {
    enabled = local.personal
  }
}

resource "github_actions_secret" "repository_1475998679" {
  for_each = local.personal ? toset(keys(local.repository_1475998679_actions_secrets)) : toset([])

  repository  = local.repository_1475998679
  secret_name = each.key
  value       = local.repository_1475998679_actions_secrets[each.key]
}
