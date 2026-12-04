# openclockinject-installer: the project, named openclockinject-installer, its
# client key, its alert, and its code mappings. openclockinject-installer is the
# C DLL of OpenClockInject's MSI custom actions, which Windows Installer loads,
# not OBS, so it reports to a project of its own.
resource "sentry_project" "openclockinject_installer" {
  name         = "openclockinject-installer"
  slug         = "openclockinject-installer"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "openclockinject_installer" {
  name         = "Default"
  organization = sentry_project.openclockinject_installer.organization
  project      = sentry_project.openclockinject_installer.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "openclockinject_installer" {
  organization = sentry_project.openclockinject_installer.organization
  project      = sentry_project.openclockinject_installer.slug
}

resource "sentry_alert" "openclockinject_installer" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.openclockinject_installer.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.openclockinject_installer.id]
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
# OpenClockInject's repository, from its root, as openclockinject's do: they
# are built from the same checkouts, whose paths their PDB records.
resource "sentry_organization_code_mapping" "openclockinject_installer" {
  for_each = local.openclockinject_checkouts

  organization   = sentry_project.openclockinject_installer.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.openclockinject.id
  project_id     = sentry_project.openclockinject_installer.internal_id
  default_branch = "master"
  stack_root     = each.value
}
