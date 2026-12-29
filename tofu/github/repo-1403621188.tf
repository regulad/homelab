# Repository 1403621188, named lime when written: the Sentry token its release workflow creates releases with,
# and the token its Dependabot auto-merge merges with; its nexus environment, which admits v* tags alone,
# with the Nexus login release.yml uploads its packages with there; and the variable that turns that upload on.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1403621188 = local.personal ? jsondecode(data.github_rest_api.repository_1403621188.body).name : ""
  repository_1403621188_actions_secrets = {
    SENTRY_AUTH_TOKEN = var.sentry_auth_tokens["terraform-lime"]
  }

  # svc-lime-ci, whose password nexus.tf generates and ansible-generated's
  # nexus_servers sets on Nexus.
  repository_1403621188_environment_secrets = {
    NEXUS_USERNAME = local.nexus_users["svc-lime-ci"].userId
    NEXUS_PASSWORD = local.personal ? random_password.nexus_ci["svc-lime-ci"].result : ""
  }
}

data "github_rest_api" "repository_1403621188" {
  endpoint = "repositories/1403621188"

  lifecycle {
    enabled = local.personal
  }
}

resource "github_actions_secret" "repository_1403621188" {
  for_each = local.personal ? toset(keys(local.repository_1403621188_actions_secrets)) : toset([])

  repository  = local.repository_1403621188
  secret_name = each.key
  value       = local.repository_1403621188_actions_secrets[each.key]
}

resource "github_dependabot_secret" "repository_1403621188" {
  repository  = local.repository_1403621188
  secret_name = "DEPENDABOT_MERGE_TOKEN"
  value       = var.github_pats.fine_grained["terraform-dependabot--lime"]

  lifecycle {
    enabled = local.personal
  }
}

# Admits only the refs its deployment policy names: the v* tags release.yml
# publishes from.
resource "github_repository_environment" "repository_1403621188" {
  repository  = local.repository_1403621188
  environment = "nexus"

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }

  lifecycle {
    enabled = local.personal
  }
}

resource "github_repository_environment_deployment_policy" "repository_1403621188" {
  repository  = local.repository_1403621188
  environment = github_repository_environment.repository_1403621188.environment
  tag_pattern = "v*"

  lifecycle {
    enabled = local.personal
  }
}

resource "github_actions_environment_secret" "repository_1403621188" {
  for_each = local.personal ? toset(keys(local.repository_1403621188_environment_secrets)) : toset([])

  repository  = local.repository_1403621188
  environment = github_repository_environment.repository_1403621188.environment
  secret_name = each.key
  value       = local.repository_1403621188_environment_secrets[each.key]

  # After the policy, so that the login is never in an environment any ref can
  # deploy to.
  depends_on = [github_repository_environment_deployment_policy.repository_1403621188]
}

# release.yml runs its upload job only while this is true.
resource "github_actions_variable" "repository_1403621188" {
  repository    = local.repository_1403621188
  variable_name = "PACKAGE_REPOSITORIES"
  value         = "true"

  lifecycle {
    enabled = local.personal
  }
}
