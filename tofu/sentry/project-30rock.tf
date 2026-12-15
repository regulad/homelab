# 30rock: the project, named 30rock, its client key, its alert, and its code
# mapping. 30rock, a Windows tray app that annotates the clips of vMix's Replay
# with the events of the Deadlock match they show, is a Go program in
# regulad/30rock, which reports through sentry-go. Its labels take a leading _,
# as no identifier may start with a digit.
resource "sentry_project" "_30rock" {
  name         = "30rock"
  slug         = "30rock"
  organization = local.organization
  teams        = [sentry_team.regulad.slug]
  platform     = "go"

  # Sentry creates neither its own key named Default nor its own alert, so the
  # key and the alert below are the project's only ones. The issue-stream
  # monitor comes with the project either way.
  default_key   = false
  default_rules = false
}

resource "sentry_key" "_30rock" {
  name         = "Default"
  organization = sentry_project._30rock.organization
  project      = sentry_project._30rock.slug
}

# The default monitor of the project's new issues, which Sentry created with
# the project.
data "sentry_project_issue_stream_monitor" "_30rock" {
  organization = sentry_project._30rock.organization
  project      = sentry_project._30rock.slug
}

resource "sentry_alert" "_30rock" {
  name              = "Send a notification for high priority issues"
  organization      = sentry_project._30rock.organization
  monitor_ids       = [data.sentry_project_issue_stream_monitor._30rock.id]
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

# The code mapping that links 30rock's stack frames to its repository, from its
# root. Its builds use -trimpath, which names each of the module's files by the
# module's path rather than the checkout's, so one mapping covers every build.
resource "sentry_organization_code_mapping" "_30rock" {
  organization   = sentry_project._30rock.organization
  integration_id = data.sentry_organization_integration.github.id
  repository_id  = sentry_organization_repository._30rock.id
  project_id     = sentry_project._30rock.internal_id
  default_branch = "master"
  stack_root     = "github.com/regulad/30rock/"
}
