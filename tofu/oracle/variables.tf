variable "tenancy_ocid" {
  type      = string
  sensitive = true
  nullable  = false
}

variable "router_next_hop_ids" {
  description = "Existing router address OCIDs; explicit IDs avoid a route/subnet/instance dependency cycle."
  type = object({
    ipv4 = string
    ipv6 = string
  })
  sensitive = true
  nullable  = false
}

# The addresses of FreeIPA's private accounts, from freeipa_users_private in
# wako's secrets.sops.yml, which prepare.sh decrypts; email.tf approves them as
# senders. Not sensitive: each address keys a sender resource, so plans and
# state name it whatever this says. SOPS keeps them out of the repository,
# which is all they need.
variable "freeipa_private_emails" {
  type     = list(string)
  nullable = false

  validation {
    condition     = alltrue([for address in var.freeipa_private_emails : can(regex("^[^@\\s]+@[^@\\s]+$", address))])
    error_message = "Each sender is one address, local part and domain."
  }
}
