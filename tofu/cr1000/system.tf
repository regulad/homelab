# System Settings. Ten concurrent sessions, as Parker decided, so that the
# provider's sessions don't lock the web interface out. The administrator
# password is provider.sops.env's, which admin_password_wo would write; it is
# left unset, so the password stays as it is.
resource "cr1000_system" "this" {
  host_name                   = "CR1000B"
  domain_name                 = "regulad-verizon-livingston.internal"
  location                    = "Other"
  unsuccessful_login_attempts = 10
  auto_refresh                = true
  lan_password_prompt         = true
  warn_before_changes         = true
  session_lifetime_seconds    = 600
  concurrent_sessions         = 10
  https_port                  = 443
  system_logging              = true
  remote_system_log_level     = "none"
  remote_system_log_host      = ""
  remote_security_log_level   = "none"
  remote_security_log_host    = ""
  dhcp_timeout_seconds        = 90
}

# The clock, from Verizon's NTP servers, in Eastern time.
resource "cr1000_date_time" "this" {
  time_zone        = "eastern_time"
  automatic_update = true
  time_servers     = ["cpe-ntpr.verizon.com", "cpe-ntpb.verizon.com", "cpe-ntpa.verizon.com"]
}

# Remote administration off: no web interface on the WAN for either family,
# and no WAN UDP traceroute. ICMP echo from the WAN answers over IPv4 only.
resource "cr1000_remote_admin" "this" {
  https_ipv4              = false
  https_ipv6              = false
  wan_ipv4_icmp_echo      = true
  wan_ipv4_udp_traceroute = false
  wan_ipv6_icmp_echo      = false
  wan_ipv6_udp_traceroute = false
}

# The LED, dimmed, turning off after five minutes.
resource "cr1000_led" "this" {
  brightness      = "dim"
  timeout_minutes = 5
}
