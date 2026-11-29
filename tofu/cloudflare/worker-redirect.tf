# redirect: the Worker that sends every request to the hosts it serves, for
# good, to the homepage at regulad.net: each parked zone's apex and www host,
# www.regulad.net, regulad.xyz's apex and www host (the site's earlier
# address), t.regulad.xyz, and every name in each zone that has no records of
# its own, tagged for Google Analytics with the host it came through. The
# well-known Worker answers regulad.xyz's /.well-known/ instead.

locals {
  # The zones that serve no site of their own, by name.
  parked_zones = {
    (cloudflare_zone.aporia_blue.name)  = cloudflare_zone.aporia_blue.id
    (cloudflare_zone.nefumllc_com.name) = cloudflare_zone.nefumllc_com.id
  }

  # The hosts the Worker serves, by host name, with their zone's id: each
  # parked zone's apex and www host, the www host of regulad.net, whose apex
  # serves the site, regulad.xyz's apex and www host, and t.regulad.xyz.
  redirect_hosts = merge(concat(
    [
      for zone, id in local.parked_zones : {
        (zone)          = id
        ("www.${zone}") = id
      }
    ],
    [{
      ("www.${cloudflare_zone.regulad_net.name}") = cloudflare_zone.regulad_net.id
      (cloudflare_zone.regulad_xyz.name)          = cloudflare_zone.regulad_xyz.id
      ("www.${cloudflare_zone.regulad_xyz.name}") = cloudflare_zone.regulad_xyz.id
      ("t.${cloudflare_zone.regulad_xyz.name}")   = cloudflare_zone.regulad_xyz.id
    }],
  )...)

  # Every zone, by name: the Worker also takes each one's names that have no
  # records of their own, which its wildcard AAAA gives a proxied address.
  wildcard_zones = merge(local.parked_zones, {
    (cloudflare_zone.regulad_xyz.name)        = cloudflare_zone.regulad_xyz.id
    (cloudflare_zone.regulad_net.name)        = cloudflare_zone.regulad_net.id
    (cloudflare_zone.doppelgangerhq_com.name) = cloudflare_zone.doppelgangerhq_com.id
  })

  # The zones' other proxied hosts, which the wildcard route would take too,
  # as a route takes precedence over a custom domain: by host name, with their
  # zone's id and the Worker that serves them, or null for the tunnel's. No
  # HTTP traffic is proxied to a host of ours (README.md), so these are the
  # other Workers' custom domains and the git tunnel's SSH host; the Worker's
  # own custom domains need no exception.
  redirect_route_exceptions = merge(
    {
      for domain in concat(
        values(cloudflare_workers_custom_domain.mta_sts),
        values(cloudflare_workers_custom_domain.autoconfig),
      ) : domain.hostname => { zone_id = domain.zone_id, script = domain.service }
    },
    {
      (cloudflare_dns_record.regulad_xyz_git_ssh_cname.name) = {
        zone_id = cloudflare_zone.regulad_xyz.id
        script  = null # The git tunnel serves it.
      }
    },
  )
}

resource "cloudflare_workers_script" "redirect" {
  account_id         = local.account_id
  script_name        = "redirect"
  main_module        = "redirect.js"
  compatibility_date = "2026-11-24"
  content            = <<-EOT
    // Every request, whatever its path, goes to the homepage for good. The
    // browser keeps the linking page as the Referer across a redirect, so the
    // host it came through travels as UTM parameters, which the site's Google
    // Analytics tag reads: each utm_* parameter the incoming link carries is
    // kept, and these fill in the names it lacks.
    const target = ${jsonencode("https://${cloudflare_zone.regulad_net.name}/")};

    export default {
      async fetch(request) {
        const incoming = new URL(request.url);
        const params = new URLSearchParams(
          [...incoming.searchParams].filter(([name]) => name.startsWith("utm_")),
        );
        const tags = {
          utm_source: "redirect",
          utm_medium: "referral",
          utm_campaign: incoming.hostname,
        };
        for (const [name, value] of Object.entries(tags)) {
          if (!params.has(name)) params.set(name, value);
        }
        const destination = new URL(target);
        destination.search = params.toString();
        return Response.redirect(destination.href, 301);
      },
    };
  EOT
}

resource "cloudflare_workers_custom_domain" "redirect" {
  for_each = local.redirect_hosts

  account_id = local.account_id
  zone_id    = each.value
  hostname   = each.key
  service    = cloudflare_workers_script.redirect.script_name
}

# Every name under each zone that has no records of its own. The route matches
# by host alone, so it would take the zones' other proxied hosts too; each of
# those has a route of its own below, which is more specific and so wins, and
# which exists before this one does.
resource "cloudflare_workers_route" "redirect" {
  for_each = local.wildcard_zones

  zone_id = each.value
  pattern = "*.${each.key}/*"
  script  = cloudflare_workers_script.redirect.script_name

  depends_on = [cloudflare_workers_route.redirect_exception]
}

resource "cloudflare_workers_route" "redirect_exception" {
  for_each = local.redirect_route_exceptions

  zone_id = each.value.zone_id
  pattern = "${each.key}/*"
  script  = each.value.script
}
