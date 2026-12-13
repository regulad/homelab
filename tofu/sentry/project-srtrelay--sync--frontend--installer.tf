# srtrelay-sync-frontend-installer: the project, named
# srtrelay-sync-frontend-installer, its client key and its alert. It is the
# Rust DLL of srtrelay-sync-frontend's MSI custom actions, which Windows
# Installer loads, not the frontend, and which reports through sentry-native,
# so it reports to a project of its own, as chronotv-installer does.
resource "sentry_project" "srtrelay_sync_frontend_installer" {
  name         = "srtrelay-sync-frontend-installer"
  slug         = "srtrelay-sync-frontend-installer"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "srtrelay_sync_frontend_installer" {
  name         = "Default"
  organization = sentry_project.srtrelay_sync_frontend_installer.organization
  project      = sentry_project.srtrelay_sync_frontend_installer.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "srtrelay_sync_frontend_installer" {
  organization = sentry_project.srtrelay_sync_frontend_installer.organization
  project      = sentry_project.srtrelay_sync_frontend_installer.slug
}

resource "sentry_alert" "srtrelay_sync_frontend_installer" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.srtrelay_sync_frontend_installer.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.srtrelay_sync_frontend_installer.id]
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
