# git: container, its HA resource, its firewall and its Ansible host: Forgejo
# and its Cloudflare tunnel, moved here from the git VM (vm-git.tf).

resource "proxmox_virtual_environment_container" "git" {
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
    size          = 32
  }

  features {
    nesting = true
  }

  initialization {
    hostname = "git"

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
    dedicated = 2048
    swap      = 1048576 # 1 TiB in MiB: effectively unlimited swap
  }

  network_interface {
    firewall = true
    # The git VM's, so the DHCP lease and git.regulad.internal follow it.
    mac_address = "BC:24:11:1D:D0:17"
    name        = "eth0"
    vlan_id     = 1
  }

  operating_system {
    template_file_id = "cephfs:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst"
    type             = "ubuntu"
  }
}

resource "proxmox_haresource" "git" {
  resource_id = "ct:${proxmox_virtual_environment_container.git.vm_id}"
  type        = "ct"
  state       = "started"
}

# In: Forgejo's web UI from ingress alone (git.regulad.xyz), and UDP from
# anywhere, for cloudflared's NAT traversal. Forgejo's SSH server is reached
# through the Cloudflare tunnel, which cloudflared connects outbound.
resource "proxmox_virtual_environment_firewall_rules" "git" {
  node_name    = proxmox_virtual_environment_container.git.node_name
  container_id = proxmox_virtual_environment_container.git.vm_id

  rule {
    type   = "in"
    action = "ACCEPT"
    macro  = "Ping"
  }

  rule {
    type   = "in"
    action = "ACCEPT"
    source = local.ingress_ipv4
    proto  = "tcp"
    dport  = "3000" # Forgejo
  }

  # UDP, for cloudflared's NAT traversal, and mDNS, which systemd-resolved
  # resolves and answers here (resolved role).
  rule {
    security_group = proxmox_virtual_environment_cluster_firewall_security_group.udp.name
  }
}

# Enabled after its rules exist, so the guest is never cut off. Proxmox applies
# its DHCP rules unless dhcp is 0, although its schema calls 0 the default; the
# guest takes its addresses by DHCP and SLAAC, which ndp's router advertisements
# carry.
resource "proxmox_virtual_environment_firewall_options" "git" {
  node_name     = proxmox_virtual_environment_container.git.node_name
  container_id  = proxmox_virtual_environment_container.git.vm_id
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

  depends_on = [proxmox_virtual_environment_firewall_rules.git]
}

# Listed in the Ansible inventory while its HA resource is requested.
resource "ansible_host" "git" {
  count = proxmox_haresource.git.state == "started" ? 1 : 0

  name = "${proxmox_virtual_environment_container.git.initialization[0].hostname}.${local.guest_domain}"
  groups = sort(setunion(
    ["gonkputer", "podman_hosts", "proxmox_containers", "ubuntu"],
    setintersection(proxmox_virtual_environment_container.git.tags, local.ansible_group_tags),
    [proxmox_virtual_environment_container.git.unprivileged ? "unprivileged_containers" : "privileged_containers"],
  ))

  # Reached through its node: Mitogen runs lxc-attach there (ansible-generated's
  # group_vars/proxmox_containers.yml).
  variables = {
    proxmox_node = ansible_host.node[proxmox_virtual_environment_container.git.node_name].name
    proxmox_vmid = proxmox_virtual_environment_container.git.vm_id
  }
}

# Forgejo's [security] SECRET_KEY, with which it encrypts what it stores
# encrypted (2FA secrets, Actions secrets, mirror and webhook credentials, an
# LDAP source's bind password), which ansible-generated writes into app.ini
# from the forgejo_secret_key output. Unset, Forgejo falls back to a constant
# its source publishes. Forgejo documents no re-encryption: values stored
# under an earlier key become unreadable and are entered again.
resource "random_password" "forgejo_secret_key" {
  length  = 64
  special = false
}

output "forgejo_secret_key" {
  value     = random_password.forgejo_secret_key.result
  sensitive = true
}

# Forgejo's other generated secrets, which ansible-generated writes into
# app.ini from the forgejo_tokens output: INTERNAL_TOKEN, with which its
# processes call each other, and the JWT secrets that sign LFS's tokens over SSH
# and OAuth2's, Actions' and the package registry's. Forgejo reads a JWT secret
# as unpadded URL-safe base64 of 32 bytes. Replacing one rotates it: apply,
# then site.yml --tags host_files on git, which restarts Forgejo; tokens issued
# under the old secrets stop working.
resource "random_password" "forgejo_internal_token" {
  length  = 64
  special = false
}

resource "random_bytes" "forgejo_jwt_secret" {
  for_each = toset(["lfs", "oauth2"])

  length = 32
}

output "forgejo_tokens" {
  value = {
    internal_token    = random_password.forgejo_internal_token.result
    lfs_jwt_secret    = replace(replace(replace(random_bytes.forgejo_jwt_secret["lfs"].base64, "+", "-"), "/", "_"), "=", "")
    oauth2_jwt_secret = replace(replace(replace(random_bytes.forgejo_jwt_secret["oauth2"].base64, "+", "-"), "/", "_"), "=", "")
  }
  sensitive = true
}

# The password of Forgejo's local administrator, svc-ansible, which
# maintenance.yml's Forgejo plays sign in to its API with; ansible-generated
# reads it from the forgejo_admin_password output. Replacing it rotates it:
# apply, then maintenance.yml --tags forgejo-admin-password on git, which sets
# it through Forgejo's own command line wherever the API refuses it.
resource "random_password" "forgejo_admin" {
  length  = 32
  special = false
}

output "forgejo_admin_password" {
  value     = random_password.forgejo_admin.result
  sensitive = true
}
