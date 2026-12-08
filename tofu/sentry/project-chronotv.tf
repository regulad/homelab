# chronotv: the project, named ChronoTV for OBS, its client key, its alert,
# and its code mappings. ChronoTV is an OBS Studio plugin, a C DLL that OBS
# loads, in regulad/ChronoTV. It was openclockinject, named OpenClockInject,
# until 2026-12-08 (moved.tf).
resource "sentry_project" "chronotv" {
  name         = "ChronoTV for OBS"
  slug         = "chronotv"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "chronotv" {
  name         = "Default"
  organization = sentry_project.chronotv.organization
  project      = sentry_project.chronotv.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "chronotv" {
  organization = sentry_project.chronotv.organization
  project      = sentry_project.chronotv.slug
}

resource "sentry_alert" "chronotv" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.chronotv.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.chronotv.id]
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

# The code mappings that link the plugin's stack frames to the repository, from
# its root. A native frame's absolute path is the one its PDB records, the
# checkout's that built it.
resource "sentry_organization_code_mapping" "chronotv" {
  for_each = local.chronotv_checkouts

  organization   = sentry_project.chronotv.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.chronotv.id
  project_id     = sentry_project.chronotv.internal_id
  default_branch = "master"
  stack_root     = each.value
}
