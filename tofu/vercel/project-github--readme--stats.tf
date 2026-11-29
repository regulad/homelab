# github-readme-stats: the project, which runs GitHub Stats Extended from the image upstream
# publishes, its environment variables PAT_1 and WHITELIST, and its production deployment.
resource "vercel_project" "github_readme_stats" {
  name                                              = "github-readme-stats"
  auto_assign_custom_domains                        = true
  automatically_expose_system_environment_variables = true
  build_machine_type                                = "basic"
  customer_success_code_visibility                  = false
  directory_listing                                 = false
  enable_affected_projects_deployments              = true
  framework                                         = "container"
  function_failover                                 = false
  git_fork_protection                               = true
  git_lfs                                           = false
  node_version                                      = "24.x"
  on_demand_concurrent_builds                       = false
  preview_deployments_disabled                      = false
  prioritise_production_builds                      = true
  protected_sourcemaps                              = false

  oidc_token_config = {
    issuer_mode = "team"
  }

  passport = {
    deployment_type = "all"
    enabled         = false
  }

  resource_config = {
    fluid                    = true
    function_default_regions = ["iad1"]
  }

  vercel_authentication = {
    deployment_type = "standard_protection_new"
  }

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "vercel_project_environment_variable" "github_readme_stats_pat_1" {
  key        = "PAT_1"
  project_id = vercel_project.github_readme_stats.id
  sensitive  = true
  target     = ["production"]
  value      = var.github_pats.pat["terraform-github--readme--stats"]
  visibility = "secret"

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# The only GitHub user the instance draws cards for, so that nobody else's cards spend
# PAT_1's rate limit or show what it can read.
resource "vercel_project_environment_variable" "github_readme_stats_whitelist" {
  key        = "WHITELIST"
  project_id = vercel_project.github_readme_stats.id
  sensitive  = false
  target     = ["production"]
  value      = "regulad"
}

# files/github-readme-stats/Dockerfile, the deployment's only file, which Vercel's Container
# runtime builds. The path is relative to the root: path_prefix strips it from each file's
# key as written, and the keys carry no leading "./".
data "vercel_project_directory" "github_readme_stats" {
  path = "files/github-readme-stats"
}

# A deployment is immutable: a change to its file replaces it, as does one to an environment
# variable, which reaches only deployments built after it. Vercel keeps each one replaced.
#
# Its top languages card counts only a user's first 100 repositories, which GitHub returns
# oldest first, so regulad's newest are left out:
# https://github.com/anuraghazra/github-readme-stats/issues/1852
resource "vercel_deployment" "github_readme_stats" {
  project_id  = vercel_project.github_readme_stats.id
  files       = data.vercel_project_directory.github_readme_stats.files
  path_prefix = data.vercel_project_directory.github_readme_stats.path
  production  = true

  lifecycle {
    replace_triggered_by = [
      vercel_project_environment_variable.github_readme_stats_pat_1,
      vercel_project_environment_variable.github_readme_stats_whitelist,
    ]
  }
}
