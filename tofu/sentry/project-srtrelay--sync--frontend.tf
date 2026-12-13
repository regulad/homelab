# srtrelay-sync-frontend: the project, named srtrelay-sync-frontend, its client
# key, its alert, and its code mapping. srtrelay-sync-frontend, a Windows tray app that relays the
# SRT streams of OBS machines running ChronoTV to vMix, lined up by the time
# each frame carries, is a Go program in regulad/srtrelay-sync-frontend, which
# reports through sentry-go.
resource "sentry_project" "srtrelay_sync_frontend" {
  name         = "srtrelay-sync-frontend"
  slug         = "srtrelay-sync-frontend"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "go"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "srtrelay_sync_frontend" {
  name         = "Default"
  organization = sentry_project.srtrelay_sync_frontend.organization
  project      = sentry_project.srtrelay_sync_frontend.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "srtrelay_sync_frontend" {
  organization = sentry_project.srtrelay_sync_frontend.organization
  project      = sentry_project.srtrelay_sync_frontend.slug
}

resource "sentry_alert" "srtrelay_sync_frontend" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.srtrelay_sync_frontend.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.srtrelay_sync_frontend.id]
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

# The code mapping that links the frontend's stack frames to its repository,
# from its root. The installer's builder, whose builds alone are given the DSN,
# builds it with -trimpath, which names each of the module's files by the
# module's path rather than the checkout's, so one mapping covers every build.
resource "sentry_organization_code_mapping" "srtrelay_sync_frontend" {
  organization   = sentry_project.srtrelay_sync_frontend.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.srtrelay_sync_frontend.id
  project_id     = sentry_project.srtrelay_sync_frontend.internal_id
  default_branch = "master"
  stack_root     = "github.com/regulad/srtrelay-sync-frontend/"
}
