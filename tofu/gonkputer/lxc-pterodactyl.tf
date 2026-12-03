# pterodactyl: container 120, its HA resource, its firewall and its Ansible host.

resource "proxmox_virtual_environment_container" "pterodactyl" {
  node_name     = "prodingus"
  start_on_boot = false
  unprivileged  = true
  tags          = [local.tags.terraform]

  console {}

  cpu {
    cores = local.cpu_threads
    limit = 2
  }

  disk {
    datastore_id  = "rbd"
    mount_options = ["discard", "lazytime"]
    replicate     = false # As set live; the provider's default is true
    size          = 16
  }

  features {
    nesting = true
  }

  initialization {
    hostname = "pterodactyl"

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
    swap = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  network_interface {
    firewall    = true
    mac_address = "BC:24:11:51:B9:AE"
    name        = "eth0"
    vlan_id     = 1
  }

  operating_system {
    template_file_id = ""
    type             = "ubuntu"
  }

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_haresource" "pterodactyl" {
  resource_id = "ct:${proxmox_virtual_environment_container.pterodactyl.vm_id}"
  type        = "ct"
  state       = "started"

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# In: the panel's nginx from ingress alone (pterodactyl.regulad.xyz).
resource "proxmox_virtual_environment_firewall_rules" "pterodactyl" {
  node_name    = proxmox_virtual_environment_container.pterodactyl.node_name
  container_id = proxmox_virtual_environment_container.pterodactyl.vm_id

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
resource "proxmox_virtual_environment_firewall_options" "pterodactyl" {
  node_name     = proxmox_virtual_environment_container.pterodactyl.node_name
  container_id  = proxmox_virtual_environment_container.pterodactyl.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.pterodactyl]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "pterodactyl" {
  count = proxmox_haresource.pterodactyl.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.pterodactyl.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["gonkputer", "php_fpm", "proxmox_containers", "pterodactyl", "ubuntu"],
    setintersection(proxmox_virtual_environment_container.pterodactyl.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.pterodactyl.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node = ansible_host.node[proxmox_virtual_environment_container.pterodactyl.node_name].name
    proxmox_vmid = proxmox_virtual_environment_container.pterodactyl.vm_id
  }
}

# The panel's MariaDB password, the DB_PASSWORD of its .env, which
# ansible-generated writes from the pterodactyl_database_password output.
# Replacing it rotates it: apply, then maintenance.yml --tags
# pterodactyl-db-password, which sets it on the database user and in the .env
# together.
resource "random_password" "pterodactyl_database" {
  length  = 32
  special = false
}

output "pterodactyl_database_password" {
  value     = random_password.pterodactyl_database.result
  sensitive = true
}

# The panel's Laravel APP_KEY, base64: and the base64 of 32 random bytes, which
# ansible-generated writes into its .env from the pterodactyl_app_key output.
# The panel encrypts with it what it stores encrypted, and decrypts with it or
# with an earlier key in APP_PREVIOUS_KEYS, so values stored under the key the
# panel was installed with stay readable. Pterodactyl documents no
# re-encryption. Replacing it adds a key: move the current one into the
# previous keys first, then apply and run site.yml --tags pterodactyl.
resource "random_bytes" "pterodactyl_app_key" {
  length = 32
}

output "pterodactyl_app_key" {
  value     = "base64:${random_bytes.pterodactyl_app_key.base64}"
  sensitive = true
}
