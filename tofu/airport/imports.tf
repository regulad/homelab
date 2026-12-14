# The adoption of the AirPort's configuration as it stands. Removed after the
# adoption apply. Each resource takes any ID: a base station has one of each.
import {
  to = airport_base_station.this
  id = "base_station"
}

import {
  to = airport_internet.this
  id = "internet"
}

import {
  to = airport_wireless.this
  id = "wireless"
}

import {
  to = airport_guest_network.this
  id = "guest_network"
}

import {
  to = airport_network.this
  id = "network"
}

import {
  to = airport_ipv6_firewall.this
  id = "ipv6_firewall"
}

import {
  to = airport_timed_access.this
  id = "timed_access"
}
