# 30rock-installer: the project, named 30rock-installer, its client key, its
# alert, and its code mapping. It takes the reports of 30rock's installer,
# native code whose PDBs 30rock's tagged builds upload, not the app's, so it
# reports to a project of its own, as srtrelay-sync-frontend-installer does.
resource "sentry_project" "_30rock_installer" {
  name         = "30rock-installer"
  slug         = "30rock-installer"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "_30rock_installer" {
  name         = "Default"
  organization = sentry_project._30rock_installer.organization
  project      = sentry_project._30rock_installer.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "_30rock_installer" {
  organization = sentry_project._30rock_installer.organization
  project      = sentry_project._30rock_installer.slug
}

resource "sentry_alert" "_30rock_installer" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project._30rock_installer.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor._30rock_installer.id]
  frequency_minutes = 0

  # Sentry's high-priority triggers, which the provider passes through
  # rather than models.
  legacy_trigger_conditions = ["new_high_priority_issue", "existing_high_priority_issue"]

  action_filters = [
    {
      logic_type = "any-short"
      actions = [
        {
          email = {
            target_type      = "issue_owners"
            fallthrough_type = "ActiveMembers"
          }
        },
      ]
    },
  ]
}

# The code mapping that links the installer's stack frames to its repository,
# from its root. Its frames carry the absolute paths of the checkout that built
# them, which its PDBs record.
resource "sentry_organization_code_mapping" "_30rock_installer" {
  for_each = local._30rock_checkouts

  organization   = sentry_project._30rock_installer.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository._30rock.id
  project_id     = sentry_project._30rock_installer.internal_id
  default_branch = "master"
  stack_root     = each.value
}
