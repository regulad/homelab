locals {
  # The organization every resource here belongs to.
  organization = "regulad"

  # Where each build of Koala's programs checks the repository out, as Windows
  # writes the path, which the code mappings of koala and koala-vcam map from.
  # Sentry matches a stack root as a literal prefix of a frame's path,
  # backslashes and case included, and writes each \ as / only after replacing
  # it.
  koala_checkouts = {
    # Release builds, by .github/workflows/build.yml on GitHub's Windows runner.
    release = "D:\\a\\Koala\\Koala\\"
    # Development builds.
    development = "D:\\repositories\\Koala\\"
  }

  # Where each build of Warlock's programs checks the repository out, as Windows
  # writes the path, which the code mappings of warlock, warlock-extcap,
  # warlock-installer and warlockctl map from. Sentry matches a stack root as a
  # literal prefix of a frame's path, backslashes and case included, and writes
  # each \ as / only after replacing it.
  warlock_checkouts = {
    # Release builds, by .github/workflows/build.yml on GitHub's Windows runner.
    release = "D:\\a\\Warlock\\Warlock\\"
    # Development builds.
    development = "D:\\repositories\\Warlock\\"
  }

  # Where each build of ChronoTV's plugin and its MSI's custom actions checks
  # the repository out, as Windows writes the path, which the code mappings of
  # chronotv and chronotv-installer map from, as Koala's and Warlock's do.
  chronotv_checkouts = {
    # Release builds, on GitHub's Windows runner.
    release = "D:\\a\\ChronoTV\\ChronoTV\\"
    # Release builds from before the rename, 0.1.3 and older, as OpenClockInject.
    release-openclockinject = "D:\\a\\OpenClockInject\\OpenClockInject\\"
    # Development builds.
    development = "D:\\repositories\\ChronoTV\\"
  }

  # Where each build of beamdump checks the repository out, as Windows writes
  # the path, which beamdump's code mappings map from, as Koala's and Warlock's
  # do.
  beamdump_checkouts = {
    # Release builds, on GitHub's Windows runner.
    release = "D:\\a\\beamdump\\beamdump\\"
    # Development builds.
    development = "D:\\repositories\\beamdump\\"
  }

  # Where each build of srtrelay-sync-frontend's MSI custom actions that
  # reports to Sentry checks the repository out, as Windows writes the path,
  # which srtrelay-sync-frontend-installer's code mappings map from, as Koala's
  # and Warlock's do. Only a tag's build, on GitHub's Windows runner, has the
  # DSN built in, so no development checkout is mapped.
  srtrelay_sync_frontend_checkouts = {
    # Builds on GitHub's Windows runner.
    release = "D:\\a\\srtrelay-sync-frontend\\srtrelay-sync-frontend\\"
  }

  # Where each build of 30rock's installer that reports to Sentry checks the
  # repository out, as Windows writes the path, which 30rock-installer's code
  # mappings map from, as srtrelay-sync-frontend-installer's do. Only a tag's
  # build, on GitHub's Windows runner, has the DSN built in, so no development
  # checkout is mapped.
  _30rock_checkouts = {
    # Builds on GitHub's Windows runner.
    release = "D:\\a\\30rock\\30rock\\"
  }

  # Where each build of tinyxnb's thumbnail handler and xnb2png checks the
  # repository out, as Windows writes the path, which tinyxnb's code mappings
  # map from, as Koala's and Warlock's do.
  tinyxnb_checkouts = {
    # Release builds, by .github/workflows/release.yml on GitHub's Windows runner.
    release = "D:\\a\\tinyxnb\\tinyxnb\\"
    # Development builds.
    development = "D:\\repositories\\tinyxnb\\"
  }

  # Where each build of lime checks the repository out, which lime's code
  # mappings map from.
  lime_checkouts = {
    # Release builds, by .github/workflows/release.yml on GitHub's Linux runners.
    release = "/home/runner/work/lime/lime/"
    # Development builds.
    development = "/var/home/regulad/repositories/lime/"
  }
}
