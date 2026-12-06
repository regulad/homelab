# srtrelay: the SRT relay's container, its HA resource, its firewall and its
# Ansible host.

resource "proxmox_virtual_environment_container" "srtrelay" {
  node_name = "prodingus"
  # HA starts the container, not Proxmox's own start on boot.
  start_on_boot = false
  unprivileged  = true
  tags          = [local.tags.amd64v3, local.tags.terraform]

  console {}

  cpu {
    cores = local.cpu_threads
    limit = 1
  }

  disk {
    datastore_id  = "rbd"
    mount_options = ["discard", "lazytime"]
    size          = 8
  }

  features {
    nesting = true
  }

  initialization {
    hostname = "srtrelay"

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
    dedicated = 1024
    swap      = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  network_interface {
    firewall = true
    name     = "eth0"
    vlan_id  = 1
  }

  operating_system {
    template_file_id = "cephfs:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst"
    type             = "ubuntu"
  }
}

resource "proxmox_haresource" "srtrelay" {
  resource_id = "ct:${proxmox_virtual_environment_container.srtrelay.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: SRT from anywhere, which the CR1000B forwards from the internet, and
# srtrelay's API from the LAN alone.
resource "proxmox_virtual_environment_firewall_rules" "srtrelay" {
  node_name    = proxmox_virtual_environment_container.srtrelay.node_name
  container_id = proxmox_virtual_environment_container.srtrelay.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "udp"
    dport  = "1337" # SRT
  }

  # Its stream list and /metrics: Prometheus scrapes it from metrics, and Gatus
  # checks it from uptime, whose address is not reserved.
  dynamic "rule" {
    for_each = local.dual_stack_lan_sources
    iterator = sources

    content {
      type   = "in"
      action = "ACCEPT"
      source = sources.value
      proto  = "tcp"
      dport  = "8080" # srtrelay's API
    }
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
resource "proxmox_virtual_environment_firewall_options" "srtrelay" {
  node_name     = proxmox_virtual_environment_container.srtrelay.node_name
  container_id  = proxmox_virtual_environment_container.srtrelay.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.srtrelay]
}

# Listed in the Ansible inventory while its HA resource is requested, with the
# MAC address arawi's static mapping fixes its IPv4 address by.
resource "ansible_host" "srtrelay" {
  count = proxmox_haresource.srtrelay.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.srtrelay.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["gonkputer", "podman_hosts", "proxmox_containers", "ubuntu"],
    setintersection(proxmox_virtual_environment_container.srtrelay.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.srtrelay.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node     = ansible_host.node[proxmox_virtual_environment_container.srtrelay.node_name].name
    proxmox_vmid     = proxmox_virtual_environment_container.srtrelay.vm_id
    eth0_mac_address = lower(proxmox_virtual_environment_container.srtrelay.network_interface[0].mac_address)
  }
}
