# Repository 1493486213, named srtrelay-sync-frontend when written: its signing
# environments, with the refs each admits, and each one's Entra ID sign-in and
# the Artifact Signing account and profile it signs with, as for Warlock; the
# release environment's Sentry token; and the DSNs that its installer's builder
# builds into the frontend and the MSI's custom actions, as Actions variables.
# tofu/azure's federated credential for each
# environment trusts runs in it alone, so the refs an environment admits are
# the refs that can sign as it. None of the signing values is secret; they are
# secrets as the repositories' other plaintext values are.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1493486213 = local.personal ? jsondecode(data.github_rest_api.repository_1493486213.body).name : ""

  # The environments tofu/azure's srtrelay_sync_frontend_profiles names, with
  # the branches and tags each admits. Its versions are release dates tagged
  # without a v, YYYY.M.D, and YYYY.M.D_1 and so on for a later release that
  # day, with no leading zeros. A tag policy is a Ruby File.fnmatch pattern,
  # which has no repetition, so the one pattern admits both forms.
  repository_1493486213_environments = {
    release = { branches = ["master"], tags = ["[0-9][0-9][0-9][0-9].[0-9]*.[0-9]*"] }
    testing = { branches = ["master", "testing"], tags = [] }
  }

  repository_1493486213_deployment_policies = merge([
    for environment, refs in local.repository_1493486213_environments : merge(
      { for pattern in refs.branches : "${environment}/branch/${pattern}" => { environment = environment, branch = pattern, tag = null } },
      { for pattern in refs.tags : "${environment}/tag/${pattern}" => { environment = environment, branch = null, tag = pattern } },
    )
  ]...)

  # By environment and name: tofu/azure's application for that environment, and
  # the profile it is granted.
  repository_1493486213_signing_secrets = merge([
    for environment, profile in data.terraform_remote_state.azure.outputs.srtrelay_sync_frontend_profiles : {
      for name, value in {
        AZURE_CLIENT_ID       = data.terraform_remote_state.azure.outputs.oauth_client_ids["srtrelay-sync-frontend-${environment}"]
        AZURE_TENANT_ID       = data.terraform_remote_state.azure.outputs.tenant_id
        AZURE_SUBSCRIPTION_ID = data.terraform_remote_state.azure.outputs.subscription_id

        ARTIFACT_SIGNING_ENDPOINT = data.terraform_remote_state.azure.outputs.artifact_signing.endpoint
        ARTIFACT_SIGNING_ACCOUNT  = data.terraform_remote_state.azure.outputs.artifact_signing.account
        ARTIFACT_SIGNING_PROFILE  = profile
      } : "${environment}/${name}" => { environment = environment, name = name, value = value }
    }
  ]...)

  # The signing secrets, and the Sentry organization token that tagged builds,
  # which only release admits, create releases and upload PDBs with.
  repository_1493486213_environment_secrets = merge(local.repository_1493486213_signing_secrets, {
    "release/SENTRY_AUTH_TOKEN" = { environment = "release", name = "SENTRY_AUTH_TOKEN", value = var.sentry_auth_tokens["terraform-srtrelay-sync-frontend"] }
  })

  # By name: the DSNs of tofu/sentry's projects for the frontend and for the
  # MSI's custom actions. A DSN is no secret, as the builds ship it.
  repository_1493486213_variables = {
    SRTRELAY_SYNC_FRONTEND_DSN           = data.terraform_remote_state.sentry.outputs.dsn["srtrelay-sync-frontend"]
    SRTRELAY_SYNC_FRONTEND_INSTALLER_DSN = data.terraform_remote_state.sentry.outputs.dsn["srtrelay-sync-frontend-installer"]
  }
}

data "github_rest_api" "repository_1493486213" {
  endpoint = "repositories/1493486213"

  lifecycle {
    enabled = local.personal
  }
}

# Each admits only the refs its deployment policies name.
resource "github_repository_environment" "repository_1493486213" {
  for_each = local.personal ? local.repository_1493486213_environments : {}

  repository  = local.repository_1493486213
  environment = each.key

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "repository_1493486213" {
  for_each = local.personal ? local.repository_1493486213_deployment_policies : {}

  repository     = local.repository_1493486213
  environment    = github_repository_environment.repository_1493486213[each.value.environment].environment
  branch_pattern = each.value.branch
  tag_pattern    = each.value.tag
}

resource "github_actions_environment_secret" "repository_1493486213" {
  for_each = local.personal ? local.repository_1493486213_environment_secrets : {}

  repository  = local.repository_1493486213
  environment = github_repository_environment.repository_1493486213[each.value.environment].environment
  secret_name = each.value.name
  value       = each.value.value
}

# Repository variables, which every run reads, in any environment or none.
resource "github_actions_variable" "repository_1493486213" {
  for_each = local.personal ? local.repository_1493486213_variables : {}

  repository    = local.repository_1493486213
  variable_name = each.key
  value         = each.value
}
