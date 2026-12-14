# The primary network, WahleNet, broadcast on all three bands with SON
# (Verizon's mesh) on, as Wi-Fi > Primary Network sets it. Its passphrase is
# wifi_psks.WahleNet in ansible-common's group_vars, which the write-only
# passphrase attributes would write; they are left unset, so it stays as it is.
resource "cr1000_wifi" "this" {
  son_enabled = true

  band_24ghz = {
    enabled            = true
    ssid               = "WahleNet"
    broadcast          = true
    security           = "wpa2wpa3"
    group_key_enabled  = true
    group_key_interval = 259200
    wmm                = true
    wmm_power_save     = true
    mac_authentication = { enabled = false, mode = "deny", addresses = [] }
  }

  band_5ghz = {
    enabled            = true
    ssid               = "WahleNet"
    broadcast          = true
    security           = "wpa2wpa3"
    group_key_enabled  = true
    group_key_interval = 259200
    wmm                = true
    wmm_power_save     = true
    mac_authentication = { enabled = false, mode = "deny", addresses = [] }
  }

  band_6ghz = {
    enabled            = true
    ssid               = "WahleNet"
    broadcast          = true
    security           = "wpa3"
    group_key_enabled  = true
    group_key_interval = 259200
    wmm                = true
    wmm_power_save     = true
    mac_authentication = { enabled = false, mode = "deny", addresses = [] }
  }
}

# The radios, Wi-Fi > Radio Management: automatic channels, and each access
# point's MTU automatic.
resource "cr1000_wifi_radio" "this" {
  keep_channel = true
  dfs_channels = true

  band_24ghz = { enabled = true, channel = "auto", width = "20/40", mode = "compatibility", mtu_mode = "auto", mtu = 1500 }
  band_5ghz  = { enabled = true, channel = "auto", width = "80", mode = "compatibility", mtu_mode = "auto", mtu = 1500 }
  band_6ghz  = { enabled = true, channel = "auto", width = "160", mode = "compatibility", mtu_mode = "auto", mtu = 1500 }
}

# The guest and IoT networks, off, with the names and security they came with.
resource "cr1000_wifi_guest" "this" {
  enabled  = false
  ssid     = "Verizon_NH6DP3-Guest"
  security = "wpa2"
}

resource "cr1000_wifi_iot" "this" {
  enabled  = false
  ssid     = "Verizon_NH6DP3-IoT"
  security = "wpa2"
}

# WPS off. The router's own PIN stays allowed, as it came, though WPS being
# off leaves it unused.
resource "cr1000_wifi_wps" "this" {
  enabled            = false
  router_pin_enabled = true
}

# Wi-Fi traffic prioritization: no device prioritized.
resource "cr1000_wifi_qos" "this" {
  devices = []
}
