# chronotv-installer: the project, named chronotv-installer, its client key,
# its alert, and its code mappings. chronotv-installer is the C DLL of
# ChronoTV's MSI custom actions, which Windows Installer loads, not OBS, so it
# reports to a project of its own. It was openclockinject-installer until
# 2026-12-08 (moved.tf).
resource "sentry_project" "chronotv_installer" {
  name         = "chronotv-installer"
  slug         = "chronotv-installer"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "chronotv_installer" {
  name         = "Default"
  organization = sentry_project.chronotv_installer.organization
  project      = sentry_project.chronotv_installer.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "chronotv_installer" {
  organization = sentry_project.chronotv_installer.organization
  project      = sentry_project.chronotv_installer.slug
}

resource "sentry_alert" "chronotv_installer" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.chronotv_installer.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.chronotv_installer.id]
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

# The code mappings that link the custom actions' stack frames to
# ChronoTV's repository, from its root, as chronotv's do: they
# are built from the same checkouts, whose paths their PDB records.
resource "sentry_organization_code_mapping" "chronotv_installer" {
  for_each = local.chronotv_checkouts

  organization   = sentry_project.chronotv_installer.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.chronotv.id
  project_id     = sentry_project.chronotv_installer.internal_id
  default_branch = "master"
  stack_root     = each.value
}
