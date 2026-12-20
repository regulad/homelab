# Repository 1504826208, named winget-regulad when written: a pre-indexed
# winget source, which its build.yml signs and publishes to GitHub Pages. Its
# release environment, with the refs it admits, its Entra ID sign-in and the
# Artifact Signing account and profile it signs with, as for Warlock; its Pages
# site, built by GitHub Actions, and the github-pages environment that deploys
# it; and a webhook on each repository whose packages it carries, which tells
# Jenkins of each release, so that it dispatches build.yml. tofu/azure's
# federated credential for release trusts runs in it alone, so the refs it
# admits are the refs that can sign as it. None of the signing values is
# secret; they are secrets as the repositories' other plaintext values are.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1504826208 = local.personal ? jsondecode(data.github_rest_api.repository_1504826208.body).name : ""

  # The environment tofu/azure's winget_regulad_profiles names, and github-pages,
  # each with the branches and tags it admits. build.yml runs on master alone:
  # at a push, on its schedule and when dispatched.
  repository_1504826208_environments = {
    release        = { branches = ["master"], tags = [] }
    "github-pages" = { branches = ["master"], tags = [] }
  }

  repository_1504826208_deployment_policies = merge([
    for environment, refs in local.repository_1504826208_environments : merge(
      { for pattern in refs.branches : "${environment}/branch/${pattern}" => { environment = environment, branch = pattern, tag = null } },
      { for pattern in refs.tags : "${environment}/tag/${pattern}" => { environment = environment, branch = null, tag = pattern } },
    )
  ]...)

  # By environment and name: tofu/azure's application for that environment, and
  # the profile it is granted.
  repository_1504826208_signing_secrets = merge([
    for environment, profile in data.terraform_remote_state.azure.outputs.winget_regulad_profiles : {
      for name, value in {
        AZURE_CLIENT_ID       = data.terraform_remote_state.azure.outputs.oauth_client_ids["winget-regulad-${environment}"]
        AZURE_TENANT_ID       = data.terraform_remote_state.azure.outputs.tenant_id
        AZURE_SUBSCRIPTION_ID = data.terraform_remote_state.azure.outputs.subscription_id

        ARTIFACT_SIGNING_ENDPOINT = data.terraform_remote_state.azure.outputs.artifact_signing.endpoint
        ARTIFACT_SIGNING_ACCOUNT  = data.terraform_remote_state.azure.outputs.artifact_signing.account
        ARTIFACT_SIGNING_PROFILE  = profile
      } : "${environment}/${name}" => { environment = environment, name = name, value = value }
    }
  ]...)

  # The repositories whose packages the source carries, by ID, with their
  # current names, which each one's own file reads.
  repository_1504826208_packages = {
    "1465174461" = local.repository_1465174461 # Koala
    "1463115679" = local.repository_1463115679 # Warlock
    "1482955935" = local.repository_1482955935 # ChronoTV
    "1493486213" = local.repository_1493486213 # srtrelay-sync-frontend
    "1497162047" = local.repository_1497162047 # 30rock
  }

  # The token of the Generic Webhook Trigger that winget-regulad's own
  # Jenkinsfile registers in master's build, which the regulad organization
  # folder runs, and which dispatches build.yml; the Jenkinsfile declares the
  # same token.
  repository_1504826208_trigger_token = "winget-regulad"
}

data "github_rest_api" "repository_1504826208" {
  endpoint = "repositories/1504826208"

  lifecycle {
    enabled = local.personal
  }
}

# Each admits only the refs its deployment policies name.
resource "github_repository_environment" "repository_1504826208" {
  for_each = local.personal ? local.repository_1504826208_environments : {}

  repository  = local.repository_1504826208
  environment = each.key

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "repository_1504826208" {
  for_each = local.personal ? local.repository_1504826208_deployment_policies : {}

  repository     = local.repository_1504826208
  environment    = github_repository_environment.repository_1504826208[each.value.environment].environment
  branch_pattern = each.value.branch
  tag_pattern    = each.value.tag
}

resource "github_actions_environment_secret" "repository_1504826208" {
  for_each = local.personal ? local.repository_1504826208_signing_secrets : {}

  repository  = local.repository_1504826208
  environment = github_repository_environment.repository_1504826208[each.value.environment].environment
  secret_name = each.value.name
  value       = each.value.value
}

# After github-pages and its policies, so that the site finds the environment
# it deploys to as defined here, not one of GitHub's making.
resource "github_repository_pages" "repository_1504826208" {
  repository = local.repository_1504826208
  build_type = "workflow"

  depends_on = [github_repository_environment_deployment_policy.repository_1504826208]

  lifecycle {
    enabled = local.personal
  }
}

# Each package's releases, as JSON, to Jenkins's Generic Webhook Trigger, which
# checks each delivery's signature. Its job takes the released action alone:
# published, created and the rest it ignores.
resource "github_repository_webhook" "repository_1504826208_packages" {
  for_each = local.personal ? local.repository_1504826208_packages : {}

  repository = each.value
  events     = ["release"]

  configuration {
    url          = "${local.generic_webhook_trigger_url}?token=${local.repository_1504826208_trigger_token}"
    content_type = "json"
    secret       = random_password.generic_webhook.result
    insecure_ssl = false
  }
}
