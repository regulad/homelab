# Repository 1497162047, named 30rock when written: its signing environments,
# with the refs each admits, and each one's Entra ID sign-in and the Artifact
# Signing account and profile it signs with, as for Warlock; and the release
# environment's Sentry token. tofu/azure's federated credential for each
# environment trusts runs in it alone, so the refs an environment admits are
# the refs that can sign as it. None of the signing values is secret; they are
# secrets as the repositories' other plaintext values are.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1497162047 = local.personal ? jsondecode(data.github_rest_api.repository_1497162047.body).name : ""

  # The environments tofu/azure's _30rock_profiles names, with the branches and
  # tags each admits. Its versions are release dates tagged without a v,
  # YYYY.M.D, and YYYY.M.D_1 and so on for a later release that day, with no
  # leading zeros. A tag policy is a Ruby File.fnmatch pattern, which has no
  # repetition, so the one pattern admits both forms.
  repository_1497162047_environments = {
    release = { branches = ["master"], tags = ["[0-9][0-9][0-9][0-9].[0-9]*.[0-9]*"] }
    testing = { branches = ["master", "testing"], tags = [] }
  }

  repository_1497162047_deployment_policies = merge([
    for environment, refs in local.repository_1497162047_environments : merge(
      { for pattern in refs.branches : "${environment}/branch/${pattern}" => { environment = environment, branch = pattern, tag = null } },
      { for pattern in refs.tags : "${environment}/tag/${pattern}" => { environment = environment, branch = null, tag = pattern } },
    )
  ]...)

  # By environment and name: tofu/azure's application for that environment, and
  # the profile it is granted.
  repository_1497162047_signing_secrets = merge([
    for environment, profile in data.terraform_remote_state.azure.outputs._30rock_profiles : {
      for name, value in {
        AZURE_CLIENT_ID       = data.terraform_remote_state.azure.outputs.oauth_client_ids["30rock-${environment}"]
        AZURE_TENANT_ID       = data.terraform_remote_state.azure.outputs.tenant_id
        AZURE_SUBSCRIPTION_ID = data.terraform_remote_state.azure.outputs.subscription_id

        ARTIFACT_SIGNING_ENDPOINT = data.terraform_remote_state.azure.outputs.artifact_signing.endpoint
        ARTIFACT_SIGNING_ACCOUNT  = data.terraform_remote_state.azure.outputs.artifact_signing.account
        ARTIFACT_SIGNING_PROFILE  = profile
      } : "${environment}/${name}" => { environment = environment, name = name, value = value }
    }
  ]...)

  # The signing secrets, and the Sentry organization token that tagged builds,
  # which only release admits, create releases and upload the installer's PDBs
  # with.
  repository_1497162047_environment_secrets = merge(local.repository_1497162047_signing_secrets, {
    "release/SENTRY_AUTH_TOKEN" = { environment = "release", name = "SENTRY_AUTH_TOKEN", value = var.sentry_auth_tokens["terraform-30rock"] }
  })
}

data "github_rest_api" "repository_1497162047" {
  endpoint = "repositories/1497162047"

  lifecycle {
    enabled = local.personal
  }
}

# Each admits only the refs its deployment policies name.
resource "github_repository_environment" "repository_1497162047" {
  for_each = local.personal ? local.repository_1497162047_environments : {}

  repository  = local.repository_1497162047
  environment = each.key

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "repository_1497162047" {
  for_each = local.personal ? local.repository_1497162047_deployment_policies : {}

  repository     = local.repository_1497162047
  environment    = github_repository_environment.repository_1497162047[each.value.environment].environment
  branch_pattern = each.value.branch
  tag_pattern    = each.value.tag
}

resource "github_actions_environment_secret" "repository_1497162047" {
  for_each = local.personal ? local.repository_1497162047_environment_secrets : {}

  repository  = local.repository_1497162047
  environment = github_repository_environment.repository_1497162047[each.value.environment].environment
  secret_name = each.value.name
  value       = each.value.value
}
