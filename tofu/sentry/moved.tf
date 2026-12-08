# moved: every past address move, so old states and backups still plan cleanly.

# regulad/parkerwahle became regulad/landing, and its project took the new name.
moved {
  from = sentry_project.parkerwahle
  to   = sentry_project.landing
}

moved {
  from = sentry_key.parkerwahle
  to   = sentry_key.landing
}

moved {
  from = sentry_alert.parkerwahle
  to   = sentry_alert.landing
}

moved {
  from = sentry_organization_code_mapping.parkerwahle
  to   = sentry_organization_code_mapping.landing
}

moved {
  from = sentry_organization_repository.parkerwahle
  to   = sentry_organization_repository.landing
}

# OpenClockInject was renamed ChronoTV on 2026-12-08, and its projects with it.
moved {
  from = sentry_project.openclockinject
  to   = sentry_project.chronotv
}

moved {
  from = sentry_key.openclockinject
  to   = sentry_key.chronotv
}

moved {
  from = sentry_alert.openclockinject
  to   = sentry_alert.chronotv
}

moved {
  from = sentry_organization_code_mapping.openclockinject
  to   = sentry_organization_code_mapping.chronotv
}

moved {
  from = sentry_project.openclockinject_installer
  to   = sentry_project.chronotv_installer
}

moved {
  from = sentry_key.openclockinject_installer
  to   = sentry_key.chronotv_installer
}

moved {
  from = sentry_alert.openclockinject_installer
  to   = sentry_alert.chronotv_installer
}

moved {
  from = sentry_organization_code_mapping.openclockinject_installer
  to   = sentry_organization_code_mapping.chronotv_installer
}

moved {
  from = sentry_organization_repository.openclockinject
  to   = sentry_organization_repository.chronotv
}
