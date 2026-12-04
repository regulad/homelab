# wako: container, its HA resource and its Ansible host: FreeIPA for
# regulad.internal (realm REGULAD.INTERNAL). The old home.arpa directory's
# consumers reach it through the freeipa stand-in (lxc-freeipa.tf). AlmaLinux,
# since Ubuntu ships no FreeIPA server.

resource "proxmox_virtual_environment_container" "wako" {
  node_name = "prodingus"
  # HA starts the container, not Proxmox's own start on boot.
  start_on_boot = false
  unprivileged  = true
  tags          = [local.tags.amd64v3, local.tags.terraform]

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
    hostname = "wako"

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
    dedicated = 4096
    swap      = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  network_interface {
    firewall = true
    name     = "eth0"
    vlan_id  = 1
  }

  operating_system {
    template_file_id = "cephfs:vztmpl/almalinux-10-default_20250930_amd64.tar.xz"
    # Proxmox's type for the CentOS family, AlmaLinux included.
    type = "centos"
  }

  depends_on = [proxmox_download_file.almalinux_10_default]
}

resource "proxmox_haresource" "wako" {
  resource_id = "ct:${proxmox_virtual_environment_container.wako.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: FreeIPA's own services, and RADIUS for softether. Not rpcbind, kadmind's
# kadmin (749) or Dogtag's 8080 and 8443, which httpd's /ca proxies.
resource "proxmox_virtual_environment_firewall_rules" "wako" {
  node_name    = proxmox_virtual_environment_container.wako.node_name
  container_id = proxmox_virtual_environment_container.wako.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "HTTP"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "HTTPS"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "LDAP"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "LDAPS"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "tcp"
    dport  = "88" # Kerberos
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "udp"
    dport  = "88" # Kerberos
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "tcp"
    dport  = "464" # Kerberos password changes
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "udp"
    dport  = "464" # Kerberos password changes
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    proto  = "udp"
    dport  = "1812" # RADIUS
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
resource "proxmox_virtual_environment_firewall_options" "wako" {
  node_name     = proxmox_virtual_environment_container.wako.node_name
  container_id  = proxmox_virtual_environment_container.wako.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.wako]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "wako" {
  count = proxmox_haresource.wako.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.wako.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["freeipa_servers", "freeradius_servers", "gonkputer", "proxmox_containers", "rhel"],
    setintersection(proxmox_virtual_environment_container.wako.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.wako.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml). arawi's DHCP static mapping reads the MAC
  # Proxmox generated.
  variables = {
    proxmox_node     = ansible_host.node[proxmox_virtual_environment_container.wako.node_name].name
    proxmox_vmid     = proxmox_virtual_environment_container.wako.vm_id
    eth0_mac_address = lower(proxmox_virtual_environment_container.wako.network_interface[0].mac_address)
  }
}

# FreeIPA's bootstrap passwords, which ansible-generated reads from the
# freeipa_passwords output: admin's, FreeIPA's built-in administrator, and the
# Directory Manager's, the same on wako and riko, which is also the password of
# Dogtag's own administrator on a server with a CA. The freeipa_server role sets
# each wherever it does not bind, as root through LDAPI, where it binds as the
# Directory Manager, so replacing one rotates it: apply, then site.yml --tags
# freeipa_server on freeipa_servers.
resource "random_password" "freeipa" {
  for_each = toset(["admin", "directory_manager"])

  length  = 32
  special = false
}

output "freeipa_passwords" {
  value     = { for account, password in random_password.freeipa : account => password.result }
  sensitive = true
}

# The passwords of FreeIPA's service accounts, and regubot's, by uid, which
# ansible-generated reads from the freeipa_user_passwords output. The
# freeipa_server role sets each on wako as it sets admin's, and each account's
# consumer binds or signs in to mail with it. Replacing one rotates it: apply,
# then site.yml --tags freeipa_server on wako, then its consumer's own run;
# between them that consumer's logins fail. Nexus's LDAP connection takes
# svc-nexus's through maintenance.yml --tags nexus-ldap-password, and regubot's
# goes into Parker's mail client by hand.
resource "random_password" "freeipa_user" {
  for_each = toset([
    "regubot",
    "svc-freeradius",
    "svc-git",
    "svc-ingress",
    "svc-jenkins",
    "svc-mail",
    "svc-nextcloud",
    "svc-nexus",
    "svc-synapse",
    "svc-vaultwarden",
  ])

  length  = 32
  special = false
}

output "freeipa_user_passwords" {
  value     = { for uid, password in random_password.freeipa_user : uid => password.result }
  sensitive = true
}
