# backup: the daily backup job, to Proxmox Backup Server.

resource "proxmox_backup_job" "daily" {
  id       = "backup-1599bab8-f41c"
  schedule = "01:00"
  enabled  = true
  storage  = proxmox_storage_pbs.pbs.id
  all      = true
  compress = "zstd"
  exclude  = [proxmox_virtual_environment_vm.aboriginal.vm_id, proxmox_virtual_environment_vm.dodo.vm_id, proxmox_virtual_environment_container.pbs.vm_id]
  fleecing = {
    enabled = true
    storage = "local-lvm"
  }
  mode              = "snapshot"
  notes_template    = "{{guestname}}"
  notification_mode = "notification-system"
  # A container's files are compared with its previous backup's by their
  # metadata, so only those that changed are read again.
  pbs_change_detection_mode = "metadata"
  prune_backups = {
    keep-daily   = "7"
    keep-weekly  = "4"
    keep-monthly = "3"
  }
  repeat_missed = true

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}
