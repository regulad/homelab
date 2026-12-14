# cr1000-pinholes: container <vmid once created>, which runs cr1000-pinholes
# every five minutes (services.yml), moving the CR1000B's IPv6 pinholes into
# its current delegated prefix between applies of tofu/cr1000; its HA resource
# and its Ansible host. It serves nothing.

resource "proxmox_virtual_environment_container" "cr1000_pinholes" {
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
    hostname = "cr1000-pinholes"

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
    dedicated = 512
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

resource "proxmox_haresource" "cr1000_pinholes" {
  resource_id = "ct:${proxmox_virtual_environment_container.cr1000_pinholes.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: ping, and mDNS. It only reaches out, to the CR1000B.
resource "proxmox_virtual_environment_firewall_rules" "cr1000_pinholes" {
  node_name    = proxmox_virtual_environment_container.cr1000_pinholes.node_name
  container_id = proxmox_virtual_environment_container.cr1000_pinholes.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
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
resource "proxmox_virtual_environment_firewall_options" "cr1000_pinholes" {
  node_name     = proxmox_virtual_environment_container.cr1000_pinholes.node_name
  container_id  = proxmox_virtual_environment_container.cr1000_pinholes.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.cr1000_pinholes]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "cr1000_pinholes" {
  count = proxmox_haresource.cr1000_pinholes.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.cr1000_pinholes.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["gonkputer", "podman_hosts", "proxmox_containers", "ubuntu"],
    setintersection(proxmox_virtual_environment_container.cr1000_pinholes.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.cr1000_pinholes.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node = ansible_host.node[proxmox_virtual_environment_container.cr1000_pinholes.node_name].name
    proxmox_vmid = proxmox_virtual_environment_container.cr1000_pinholes.vm_id
  }
}
