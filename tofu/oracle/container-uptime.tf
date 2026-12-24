# uptime: a mirror of uptime's Gatus on gonkputer, as a Container Instance in
# pubsub, and the configuration it runs, derived from uptime's own.

locals {
  # uptime's Gatus configuration: the template Ansible renders for uptime,
  # read as YAML, which it is, its Jinja kept inside values.
  uptime_gatus      = yamldecode(file("${path.module}/../../ansible-generated/files/uptime.regulad.internal/etc/gatus/config.yaml.j2"))
  uptime_host_vars  = yamldecode(file("${path.module}/../../ansible-generated/inventory/host_vars/uptime.regulad.internal/main.yml"))
  uptime_group_vars = yamldecode(file("${path.module}/../../ansible-generated/inventory/group_vars/all.yml"))

  # Each Ansible value a mirrored check names, as uptime's rendering resolves
  # it, from where Ansible reads it. The checks the mirror leaves out, and the
  # parts of the configuration it replaces, name others.
  uptime_ansible_values = {
    "{{ freeipa_server.fqdn }}" = local.uptime_group_vars.freeipa_server.fqdn
    "{{ srtrelay_ports.api }}"  = tostring(local.uptime_group_vars.srtrelay_ports.api)
    # riko's host_vars compose it from its inventory name, the instance's
    # display name.
    "{{ hostvars['riko'].freeipa_server_hostname }}" = "${oci_core_instance.riko.display_name}.${local.uptime_group_vars.freeipa_server.domain}"
  }

  # The mirror's checks: uptime's, but for those marked x-home-only, each with
  # its URL's Ansible values resolved, and without its custom alerts, the
  # reboot hooks webhookd on gonkputer runs.
  uptime_mirror_endpoints = [
    for endpoint in local.uptime_gatus.endpoints : merge(endpoint, {
      url = join("", [
        for piece in regexall("\\{\\{[^}]*\\}\\}|[^{]+|\\{", endpoint.url) :
        lookup(local.uptime_ansible_values, piece, piece)
      ])
      alerts = [for alert in try(endpoint.alerts, []) : alert if alert.type != "custom"]
    })
    if !try(endpoint["x-home-only"], false)
  ]

  # uptime's configuration, but for what is uptime's own: no sign-in, as
  # authentik's uptime application answers uptime.regulad.xyz alone, so the
  # mirror's dashboard is open to what pubsub admits (subnet-public.tf); its
  # web server on IPv4 alone, as a container instance has no IPv6; and its
  # Discord messages titled, as both instances post to the same channels.
  uptime_mirror_gatus = merge(
    { for key, value in local.uptime_gatus : key => value if !contains(["x-shared", "security", "web", "alerting", "endpoints"], key) },
    {
      web = merge(local.uptime_gatus.web, { address = "0.0.0.0" })
      alerting = merge(
        { for type, provider in local.uptime_gatus.alerting : type => provider if type != "custom" },
        { discord = merge(local.uptime_gatus.alerting.discord, { title = ":helmet_with_white_cross: Gatus (OCI mirror)" }) },
      )
      endpoints = local.uptime_mirror_endpoints
    },
  )
  uptime_mirror_config = join("", [
    "# Rendered by tofu/oracle's container-uptime.tf from uptime's Gatus configuration.\n",
    yamlencode(local.uptime_mirror_gatus),
  ])

  # What Gatus substitutes into the configuration, as uptime's env file holds
  # it (its main.yml), with webhookd's login and the sign-in's secret left out;
  # and the directory of the homelab's own roots (the trust volume), which Go
  # trusts beside the image's public ones, as uptime trusts its host's store.
  uptime_mirror_environment = {
    GATUS_DISCORD_WEBHOOK_URL_REGULAD  = var.uptime_gatus_secrets.gatus_discord_webhook_url_regulad
    GATUS_DISCORD_WEBHOOK_URL_MINORS   = var.uptime_gatus_secrets.gatus_discord_webhook_url_minors
    GATUS_DISCORD_WEBHOOK_URL_CHESMOND = var.uptime_gatus_secrets.gatus_discord_webhook_url_chesmond
    GATUS_DISCORD_WEBHOOK_URL_BEEHIVE  = var.uptime_gatus_secrets.gatus_discord_webhook_url_beehive
    GATUS_TELEGRAM_TOKEN               = var.uptime_gatus_secrets.gatus_telegram_token
    GATUS_TELEGRAM_CHAT_ID             = var.uptime_gatus_secrets.gatus_telegram_chat_id
    GATUS_ARCHIVE_AUTHORIZATION        = "Basic ${base64encode("${var.uptime_gatus_secrets.gatus_archive_username}:${var.uptime_gatus_secrets.gatus_archive_password}")}"
    GATUS_RSSHUB_CODE                  = md5("/healthz${var.uptime_gatus_secrets.rsshub_access_key}")
    SSL_CERT_DIR                       = "/etc/ssl/homelab"
  }

  # The homelab's roots of trust, which the ca_trust role puts in each host's
  # store: wako's and riko's LDAPS certificates chain to FreeIPA's.
  uptime_mirror_roots = yamldecode(file("${path.module}/../../ansible-common/roles/ca_trust/defaults/main.yml")).ca_trust_trusted
}

# The mirror's configuration, which a plan shows here as YAML: the container
# instance takes it base64-encoded alone.
resource "terraform_data" "uptime_gatus_config" {
  input = local.uptime_mirror_config
}

# Every change replaces it, as the provider forces replacement for any change to
# its containers, volumes or environment; its checks pause meanwhile.
resource "oci_container_instances_container_instance" "uptime" {
  display_name             = "uptime"
  compartment_id           = var.tenancy_ocid
  availability_domain      = local.availability_domains.ad_1
  shape                    = "CI.Standard.A1.Flex"
  container_restart_policy = "ALWAYS"
  freeform_tags            = { "managed-by" = "opentofu" }

  containers {
    display_name = "gatus"
    # Gatus's release, pinned: a container instance pulls its image only as it
    # starts, so uptime's stable channel would hold it at whichever release its
    # last start found. From Docker Hub itself, not Nexus's proxy on gonkputer,
    # so that it starts while the homelab is down; published for arm64.
    image_url             = "docker.io/twinproduction/gatus:v5.38.0"
    environment_variables = local.uptime_mirror_environment

    security_context {
      security_context_type        = "LINUX"
      is_root_file_system_readonly = true
    }

    # Where uptime's Quadlet mounts its /etc/gatus, so the configuration's
    # paths are the same.
    volume_mounts {
      mount_path   = "/config"
      volume_name  = "config"
      is_read_only = true
    }

    volume_mounts {
      mount_path   = "/etc/ssl/homelab"
      volume_name  = "trust"
      is_read_only = true
    }

    volume_mounts {
      mount_path  = "/data"
      volume_name = "data"
    }
  }

  # tailscalerouter's Unbound, which pubsub's hosts resolve through and which
  # answers the homelab's and the tailnet's names, then OCI's own resolver, so
  # that public names resolve while the router is down.
  dns_config {
    nameservers = [local.router_ipv4_address, "169.254.169.254"]
  }

  # The shape's minimum.
  shape_config {
    memory_in_gbs = 1
    ocpus         = 1
  }

  # Its public address is for IPv4 egress, which the internet gateway gives
  # only to public addresses; pubsub's lists admit none of the internet's
  # connections to it.
  vnics {
    display_name          = "uptime"
    subnet_id             = oci_core_subnet.services.id
    hostname_label        = "uptime"
    is_public_ip_assigned = true
  }

  volumes {
    name        = "config"
    volume_type = "CONFIGFILE"

    configs {
      file_name = "config.yaml"
      data      = base64encode(terraform_data.uptime_gatus_config.output)
    }

    # The client certificate ingress's mtls sites ask of it, uptime's own.
    configs {
      file_name = "client.crt"
      data      = base64encode(local.uptime_host_vars.gatus_client_certificate)
    }

    configs {
      file_name = "client.key"
      data      = base64encode(var.uptime_gatus_secrets.gatus_client_key)
    }
  }

  volumes {
    name        = "trust"
    volume_type = "CONFIGFILE"

    dynamic "configs" {
      for_each = toset(local.uptime_mirror_roots)
      content {
        file_name = "${configs.value}.crt"
        data      = filebase64("${path.module}/../../ansible-common/roles/ca_trust/files/trusted/${configs.value}.crt")
      }
    }
  }

  # Gatus's results (the configuration's storage), kept while the instance
  # runs, as each replacement starts it afresh.
  volumes {
    name          = "data"
    volume_type   = "EMPTYDIR"
    backing_store = "EPHEMERAL_STORAGE"
  }

  lifecycle {
    precondition {
      condition     = !strcontains(local.uptime_mirror_config, "{{")
      error_message = "A check the mirror runs names an Ansible value that local.uptime_ansible_values doesn't resolve."
    }

    # Gatus substitutes an unset variable as empty.
    precondition {
      condition = alltrue([
        for match in regexall("\\$\\{([A-Za-z0-9_]+)\\}", local.uptime_mirror_config) :
        contains(keys(local.uptime_mirror_environment), match[0])
      ])
      error_message = "The mirror's configuration names a variable that local.uptime_mirror_environment doesn't set."
    }
  }
}
