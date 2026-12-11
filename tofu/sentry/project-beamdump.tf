# beamdump: the project, named beamdump, its client key, its alert, and its
# code mappings. beamdump, a playback device for Windows that plays nowhere, is
# a Rust program in regulad/beamdump.
resource "sentry_project" "beamdump" {
  name         = "beamdump"
  slug         = "beamdump"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "rust"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "beamdump" {
  name         = "Default"
  organization = sentry_project.beamdump.organization
  project      = sentry_project.beamdump.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "beamdump" {
  organization = sentry_project.beamdump.organization
  project      = sentry_project.beamdump.slug
}

resource "sentry_alert" "beamdump" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project.beamdump.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor.beamdump.id]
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

# The code mappings that link the program's stack frames to its repository,
# from its root. Its frames carry the absolute paths of the checkout that built
# it: a native frame's absolute path is its PDB's, which rustc and its linker
# write from the build's working directory.
#
# WONTFIX: beamdump's dependencies, from crates.io, and Rust's standard library
# get no mapping. They are upstream repositories, and Sentry links only to
# repositories its GitHub integration reaches, which is installed on regulad's
# account alone. Their frames stay unlinked.
resource "sentry_organization_code_mapping" "beamdump" {
  for_each = local.beamdump_checkouts

  organization   = sentry_project.beamdump.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository.beamdump.id
  project_id     = sentry_project.beamdump.internal_id
  default_branch = "master"
  stack_root     = each.value
}
