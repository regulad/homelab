# srtrelay-sync-frontend-installer: the project, named
# srtrelay-sync-frontend-installer, its client key, its alert, and its code
# mappings. It is the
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

# The code mappings that link the custom actions' stack frames to their
# repository, from its root. Their frames carry the absolute paths of the
# checkout that built them, which rustc and its linker write into the PDB.
#
# WONTFIX: sentry-native, which the custom actions compile in, and their
# crates.io dependencies get no mapping. They are upstream repositories, and
# Sentry links only to repositories its GitHub integration reaches, which is
# installed on regulad's account alone. Their frames stay unlinked.
resource "sentry_organization_code_mapping" "srtrelay_sync_frontend_installer" {
  for_each = local.srtrelay_sync_frontend_checkouts

  organization   = sentry_project.srtrelay_sync_frontend_installer.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.srtrelay_sync_frontend.id
  project_id     = sentry_project.srtrelay_sync_frontend_installer.internal_id
  default_branch = "master"
  stack_root     = each.value
}
