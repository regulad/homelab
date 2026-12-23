# Repository 1508939759, named flatpak-regulad when written: a Flatpak
# repository that its build.yml builds, signs and publishes to GitHub Pages. Its
# release environment, which the signing job runs in, with the age key that job
# decrypts the repository's GPG key with; and its Pages site, built by GitHub
# Actions, and the github-pages environment that deploys it.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1508939759 = local.personal ? jsondecode(data.github_rest_api.repository_1508939759.body).name : ""

  # Each environment, with the branches it admits. build.yml signs and publishes
  # from master alone.
  repository_1508939759_environments = {
    release        = "master"
    "github-pages" = "master"
  }
}

data "github_rest_api" "repository_1508939759" {
  endpoint = "repositories/1508939759"

  lifecycle {
    enabled = local.personal
  }
}

# Each admits only the branch its deployment policy names.
resource "github_repository_environment" "repository_1508939759" {
  for_each = local.personal ? local.repository_1508939759_environments : {}

  repository  = local.repository_1508939759
  environment = each.key

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "repository_1508939759" {
  for_each = local.personal ? local.repository_1508939759_environments : {}

  repository     = local.repository_1508939759
  environment    = github_repository_environment.repository_1508939759[each.key].environment
  branch_pattern = each.value
}

resource "github_actions_environment_secret" "repository_1508939759" {
  repository  = local.repository_1508939759
  environment = github_repository_environment.repository_1508939759["release"].environment
  secret_name = "SOPS_AGE_KEY"
  value       = var.flatpak_regulad.sops_age_key

  # After the policy, so that the key is never in an environment any ref can
  # deploy to.
  depends_on = [github_repository_environment_deployment_policy.repository_1508939759]

  lifecycle {
    enabled = local.personal
  }
}

# After github-pages and its policy, so that the site finds the environment it
# deploys to as defined here, not one of GitHub's making.
resource "github_repository_pages" "repository_1508939759" {
  repository = local.repository_1508939759
  build_type = "workflow"

  depends_on = [github_repository_environment_deployment_policy.repository_1508939759]

  lifecycle {
    enabled = local.personal
  }
}
