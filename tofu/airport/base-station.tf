# The base station itself, AirPort Utility's Base Station tab. Its password is
# the Wi-Fi network's, wifi_psks.WahleNet in ansible-common's group_vars, which
# password_wo would write; it is left unset, so the password stays as it is.
resource "airport_base_station" "this" {
  name = "Parker's AirPort Extreme"
}
