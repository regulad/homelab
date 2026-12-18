# storage: the storages, node-local and on Ceph. The Ceph pools and filesystem are in ceph.tf.

resource "proxmox_storage_directory" "local" {
  id               = "local"
  path             = "/var/lib/vz"
  content          = ["backup", "images", "import", "iso", "snippets", "vztmpl"]
  create_base_path = true
  create_subdirs   = true
  disable          = false
  nodes            = []
  shared           = false

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_storage_lvmthin" "local_lvm" {
  id           = "local-lvm"
  volume_group = "pve"
  thin_pool    = "data"
  content      = ["images", "rootdir"]
  disable      = false
  nodes        = []

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_storage_rbd" "rbd" {
  id      = "rbd"
  pool    = proxmox_ceph_pool.rbd_ssd.name
  content = ["images", "rootdir"]

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# Created by Proxmox's "Add as storage" with the pool, so it shares the pool's name.
resource "proxmox_storage_rbd" "rbd_cmr" {
  id      = "rbd_cmr"
  pool    = proxmox_ceph_pool.rbd_cmr.name
  content = ["images", "rootdir"]

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_storage_cephfs" "cephfs" {
  id      = "cephfs"
  fs_name = proxmox_ceph_fs.cephfs.name
  content = ["backup", "import", "iso", "snippets", "vztmpl"]
  options = "fsc"

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# Proxmox Backup Server on the pbs container, which keeps gonkputer's backups in
# B2 (ansible-generated's pbs role, whose pbs_servers group names the datastore
# and the login). Proxmox VE signs in as pve@pbs, pins the fingerprint of PBS's
# self-signed certificate, and encrypts each backup with var.pbs_encryption_key
# before it leaves the node.
resource "proxmox_storage_pbs" "pbs" {
  id             = "pbs"
  server         = "${proxmox_virtual_environment_container.pbs.initialization[0].hostname}.${local.guest_domain}"
  datastore      = "gonkputer"
  username       = "pve@pbs"
  password       = random_password.pbs_pve.result
  fingerprint    = "ab:c4:68:24:c7:99:cc:91:dc:3c:95:4f:ce:01:0b:a5:34:38:6d:8b:59:a2:eb:fb:47:64:dd:46:42:3a:17:08" # PBS's certificate, until 3026, from `proxmox-backup-manager cert info` on pbs
  encryption_key = var.pbs_encryption_key
  content        = ["backup"]
}
