# openclockinject: the project, named OpenClockInject, its client key, its
# alert, and its code mappings. OpenClockInject is an OBS Studio plugin, a C
# DLL that OBS loads, in regulad/OpenClockInject.
resource "sentry_project" "openclockinject" {
  name         = "OpenClockInject"
  slug         = "openclockinject"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "native"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "openclockinject" {
  name         = "Default"
  organization = sentry_project.openclockinject.organization
  project      = sentry_project.openclockinject.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "openclockinject" {
  organization = sentry_project.openclockinject.organization
  project      = sentry_project.openclockinject.slug
}

resource "sentry_alert" "openclockinject" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.openclockinject.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.openclockinject.id]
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
resource "sentry_organization_code_mapping" "openclockinject" {
  for_each = local.openclockinject_checkouts

  organization   = sentry_project.openclockinject.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.openclockinject.id
  project_id     = sentry_project.openclockinject.internal_id
  default_branch = "master"
  stack_root     = each.value
}
