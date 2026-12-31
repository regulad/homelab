# mappings: PCI, USB and directory resource mappings.

resource "proxmox_hardware_mapping_pci" "ax200" {
  name = "AX200"
  map = [
    {
      comment = null
      id      = "8086:2723" # Intel Wi-Fi 6 AX200
      # FIXME(#7): the group with the dead W5500 off the bus; a working card in its
      # slot puts this at 30. Revisit when it is replaced.
      iommu_group  = 29
      node         = "prodingus"
      path         = "0000:08:00.0"
      subsystem_id = "8086:0084" # Intel
    },
  ]
  mediated_devices = false

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_hardware_mapping_pci" "rx6800" {
  name = "RX6800"
  map = [
    {
      comment = null
      id      = "1002:73bf" # AMD Radeon RX 6800 (Navi 21)
      # FIXME(#7): the group with the dead W5500 off the bus; a working card in its
      # slot puts this at 28. Revisit when it is replaced.
      iommu_group  = 27
      node         = "prodingus"
      path         = "0000:07:00"
      subsystem_id = "1462:3961" # MSI
    },
  ]
  mediated_devices = false

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_hardware_mapping_pci" "upd720201" {
  name = "uPD720201"
  map = [
    {
      comment = null
      id      = "1912:0014" # Renesas uPD720201 USB 3.0 host controller
      # FIXME(#7): the group with the dead W5500 off the bus; a working card in its
      # slot puts this at 32. Revisit when it is replaced.
      iommu_group  = 31
      node         = "prodingus"
      path         = "0000:0a:00.0"
      subsystem_id = "ffff:ffff" # the card sets none, and Proxmox requires what it reports
    },
  ]
  mediated_devices = false
}

resource "proxmox_hardware_mapping_usb" "ax200" {
  name = "AX200"
  map = [
    {
      comment = null
      id      = "8087:0029" # Intel AX200 Bluetooth
      node    = "prodingus"
      path    = null
    },
  ]

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_hardware_mapping_dir" "cephfs" {
  name = "cephfs"
  map = [
    {
      node = "prodingus"
      path = "/mnt/pve/cephfs"
    },
  ]

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}
