# Each project's DSN, by project slug: the public DSN of its Default key, which
# ansible-generated delivers to the services that report to it, and tofu/vercel
# and tofu/github to the builds of the apps that do. A DSN only lets
# a client send events, and apps ship it in their code, so it is no secret; the
# provider marks it sensitive only because the same map holds the deprecated
# secret DSN.
output "dsn" {
  value = {
    for key in [
      sentry_key.beamdump,
      sentry_key.chronotv,
      sentry_key.chronotv_installer,
      sentry_key.doppelganger,
      sentry_key.koala,
      sentry_key.koala_vcam,
      sentry_key.landing,
      sentry_key.lime,
      sentry_key.ml4webedit,
      sentry_key.peppercord,
      sentry_key.pheidippides_administrate,
      sentry_key.pheidippides_locate,
      sentry_key.pheidippides_notify,
      sentry_key.picture_triangulator,
      sentry_key.rosellaview,
      sentry_key.srtrelay_sync_frontend,
      sentry_key.srtrelay_sync_frontend_installer,
      sentry_key.tinyxnb,
      sentry_key.warlock,
      sentry_key.warlock_extcap,
      sentry_key.warlock_installer,
      sentry_key.warlockctl,
    ] : key.project => nonsensitive(key.dsn["public"])
  }
}
