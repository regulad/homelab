# matrix: container, its HA resource, its firewall and its Ansible host: Synapse
# and its bridges, moved here from the matrix VM (vm-matrix.tf), behind Caddy on
# ingress.

locals {
  # Synapse's appservices: the double puppet, heisenbridge and each mautrix
  # bridge.
  matrix_appservices = toset([
    "discord",
    "doublepuppet",
    "heisenbridge",
    "messenger",
    "meta",
    "slack",
    "telegram",
    "whatsapp",
  ])
}

resource "proxmox_virtual_environment_container" "matrix" {
  node_name = "prodingus"
  # HA starts the container, not Proxmox's own start on boot.
  start_on_boot = false
  unprivileged  = true
  tags          = [local.tags.amd64v3, local.tags.terraform]

  console {}

  cpu {
    cores = local.cpu_threads
    limit = 4
  }

  disk {
    datastore_id  = "rbd"
    mount_options = ["discard", "lazytime"]
    size          = 32
  }

  features {
    nesting = true
  }

  initialization {
    hostname = "matrix"

    ip_config {
      ipv4 {
        address = "dhcp"
      }

      ipv6 {
        address = "auto"
      }
    }
  }

  memory {
    dedicated = 8192
    swap      = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  # Synapse's database: the Postgres cluster's data directory. Proxmox's backups
  # leave a volume mount point out unless backup is set.
  mount_point {
    backup        = true
    mount_options = ["discard", "lazytime"]
    path          = "/mnt/synapse"
    size          = "128G"
    volume        = "rbd"
  }

  network_interface {
    firewall = true
    # The matrix VM's, so the DHCP lease and matrix.regulad.internal follow it.
    mac_address = "BC:24:11:B3:AB:5D"
    name        = "eth0"
    vlan_id     = 1
  }

  operating_system {
    template_file_id = "cephfs:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst"
    type             = "ubuntu"
  }
}

resource "proxmox_haresource" "matrix" {
  resource_id = "ct:${proxmox_virtual_environment_container.matrix.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: Synapse, behind nginx, from ingress alone (matrix.regulad.xyz). Synapse
# reaches its bridges over localhost.
resource "proxmox_virtual_environment_firewall_rules" "matrix" {
  node_name    = proxmox_virtual_environment_container.matrix.node_name
  container_id = proxmox_virtual_environment_container.matrix.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    source = local.ingress_ipv4
    macro  = "HTTP"
  }

  # mDNS, which systemd-resolved resolves and answers here (resolved role).
  rule {
    security_group = proxmox_virtual_environment_cluster_firewall_security_group.mdns.name
  }
}

# Enabled after its rules exist, so the guest is never cut off. Proxmox applies
# its DHCP rules unless dhcp is 0, although its schema calls 0 the default; the
# guest takes its addresses by DHCP and SLAAC, which ndp's router advertisements
# carry.
resource "proxmox_virtual_environment_firewall_options" "matrix" {
  node_name     = proxmox_virtual_environment_container.matrix.node_name
  container_id  = proxmox_virtual_environment_container.matrix.vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  ipfilter      = false
  log_level_in  = "nolog"
  log_level_out = "nolog"
  macfilter     = true
  ndp           = true
  output_policy = "ACCEPT"
  radv          = false

  depends_on = [proxmox_virtual_environment_firewall_rules.matrix]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "matrix" {
  count = proxmox_haresource.matrix.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.matrix.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["gonkputer", "matrix", "podman_hosts", "proxmox_containers", "ubuntu"],
    setintersection(proxmox_virtual_environment_container.matrix.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.matrix.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node = ansible_host.node[proxmox_virtual_environment_container.matrix.node_name].name
    proxmox_vmid = proxmox_virtual_environment_container.matrix.vm_id
  }
}

# Each appservice's tokens, which ansible-generated writes into Synapse's
# registration of it and into the bridge's own config, from the
# matrix_appservice_tokens output. The bridges also log their users in with the
# double puppet's as_token; Synapse never sends its hs_token, as its
# registration has no url, but requires one. Replacing a token rotates it: apply,
# then site.yml --tags host_files on matrix, which restarts what reads it.
resource "random_password" "matrix_as_token" {
  for_each = local.matrix_appservices

  length  = 64
  special = false
}

resource "random_password" "matrix_hs_token" {
  for_each = local.matrix_appservices

  length  = 64
  special = false
}

# The secret of Synapse's shared-secret login module, which lets its holder log
# in as any user.
resource "random_password" "matrix_shared_secret_auth" {
  length  = 128
  special = false
}

output "matrix_appservice_tokens" {
  value = {
    for name in local.matrix_appservices : name => {
      as_token = random_password.matrix_as_token[name].result
      hs_token = random_password.matrix_hs_token[name].result
    }
  }
  sensitive = true
}

output "matrix_shared_secret_auth_secret" {
  value     = random_password.matrix_shared_secret_auth.result
  sensitive = true
}
