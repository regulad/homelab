# The freeipa source's bind password (source-freeipa.tf): svc-authentik's on
# the old FreeIPA server. authentik never returns it, so it is sent at every
# update of the source.
variable "ldap_bind_password" {
  type      = string
  sensitive = true
  nullable  = false
}
