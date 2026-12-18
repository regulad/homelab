# pbs: container, its HA resource and its Ansible host: Proxmox Backup Server,
# which ansible-generated's pbs role installs and configures. Its datastore,
# gonkputer, lives in tofu/backblaze's regulad-pbs bucket; the container holds
# only the datastore's local cache, on its own RBD mount point, and PBS's
# configuration. It is left out of the backup job (backup.tf): rebuilt, it
# re-attaches the datastore from the bucket.

resource "proxmox_virtual_environment_container" "pbs" {
  node_name = "prodingus"
  # HA starts the container, not Proxmox's own start on boot.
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
    size          = 16
  }

  features {
    nesting = true
  }

  initialization {
    hostname = "pbs"

    ip_config {
      ipv4 {
        address = "dhcp"
      }

      ipv6 {
        address = "auto"
      }
    }
  }

  # Proxmox recommends 4 GiB for the OS, the filesystem cache and PBS's daemons,
  # plus at least 1 GiB per TiB of storage: enough for a datastore of 2 TiB.
  memory {
    dedicated = 6144
    swap      = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  # The datastore's local cache, which PBS requires to persist: recently used
  # chunks and the metadata it works from, for which Proxmox recommends 64 to
  # 128 GiB. Declared at creation, since adding a mount point later replaces
  # the container. Proxmox's backups skip a volume mount point unless backup is
  # set. It holds only chunks and their metadata: nothing on it is run, nor is a
  # device or setuid.
  mount_point {
    backup        = false
    mount_options = ["discard", "lazytime", "nodev", "noexec", "nosuid"]
    path          = "/mnt/datastore/gonkputer"
    size          = "64G"
    volume        = "rbd"
  }

  network_interface {
    firewall = true
    name     = "eth0"
    vlan_id  = 1
  }

  operating_system {
    template_file_id = "cephfs:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
    type             = "debian"
  }

  depends_on = [proxmox_download_file.debian_13_standard]
}

resource "proxmox_haresource" "pbs" {
  resource_id = "ct:${proxmox_virtual_environment_container.pbs.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: PBS's API and web interface, from the homelab's own hosts and the tailnet:
# Proxmox VE backs up and restores through it from the node.
resource "proxmox_virtual_environment_firewall_rules" "pbs" {
  node_name    = proxmox_virtual_environment_container.pbs.node_name
  container_id = proxmox_virtual_environment_container.pbs.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
  }

  dynamic "rule" {
    for_each = local.dual_stack_internal_sources
    iterator = sources

    content {
      type   = "in"
      action = "ACCEPT"
      source = sources.value
      proto  = "tcp"
      dport  = "8007" # Proxmox Backup Server
    }
  }
}

# Enabled after its rules exist, so the guest is never cut off. Proxmox applies
# its DHCP rules unless dhcp is 0, although its schema calls 0 the default; the
# guest takes its addresses by DHCP and SLAAC, which ndp's router advertisements
# carry.
resource "proxmox_virtual_environment_firewall_options" "pbs" {
  node_name     = proxmox_virtual_environment_container.pbs.node_name
  container_id  = proxmox_virtual_environment_container.pbs.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.pbs]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "pbs" {
  count = proxmox_haresource.pbs.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.pbs.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["debian", "gonkputer", "pbs_servers", "proxmox_containers"],
    setintersection(proxmox_virtual_environment_container.pbs.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.pbs.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node = ansible_host.node[proxmox_virtual_environment_container.pbs.node_name].name
    proxmox_vmid = proxmox_virtual_environment_container.pbs.vm_id
  }
}

# The password of pve@pbs, the PBS user Proxmox VE backs up and restores as.
# ansible-generated's pbs role sets it on PBS from the pbs_pve_password output.
# A PBS API token would not do: PBS generates a token's secret itself, so
# nothing here could hold it.
resource "random_password" "pbs_pve" {
  length  = 32
  special = false
}

output "pbs_pve_password" {
  value     = random_password.pbs_pve.result
  sensitive = true
}
