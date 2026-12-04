# Repository 1483787459, named fe-msi-kit when written: the token its Dependabot auto-merge merges with.
locals {
  # Its current name, which GitHub's API takes. The settings bot owns the name.
  repository_1483787459 = local.personal ? jsondecode(data.github_rest_api.repository_1483787459.body).name : ""
}

data "github_rest_api" "repository_1483787459" {
  endpoint = "repositories/1483787459"

  lifecycle {
    enabled = local.personal
  }
}

resource "github_dependabot_secret" "repository_1483787459" {
  repository  = local.repository_1483787459
  secret_name = "DEPENDABOT_MERGE_TOKEN"
  value       = var.github_pats.fine_grained["terraform-dependabot--fe---msi---kit"]

  lifecycle {
    enabled = local.personal
  }
}
