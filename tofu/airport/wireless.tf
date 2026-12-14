# The Wi-Fi network on both radios, AirPort Utility's Wireless tab. Its password
# is wifi_psks.WahleNet in ansible-common's group_vars, which password_wo would
# write; it is left unset, so the password stays as it is.
resource "airport_wireless" "this" {
  network_mode   = "create"
  network_name   = "WahleNet"
  security       = "wpa2-personal"
  hidden         = false
  region         = 0 # United States
  channel_2_4ghz = "automatic"
  channel_5ghz   = "automatic"
}

# The guest network, off.
resource "airport_guest_network" "this" {
  enabled = false
}
