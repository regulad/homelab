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

# uptime's Gatus secrets, which prepare.sh decrypts, for its mirror
# (container-uptime.tf): the Discord webhooks, from tofu/discord; from uptime's
# secrets.sops.yml in ansible-generated, the Telegram bot, archive's login, and
# the client certificate's key; and from rsshub's, RSSHub's access key.
variable "uptime_gatus_secrets" {
  type = object({
    gatus_discord_webhook_url_regulad  = string
    gatus_discord_webhook_url_minors   = string
    gatus_discord_webhook_url_chesmond = string
    gatus_discord_webhook_url_beehive  = string
    gatus_telegram_token               = string
    gatus_telegram_chat_id             = string
    gatus_archive_username             = string
    gatus_archive_password             = string
    gatus_client_key                   = string
    rsshub_access_key                  = string
  })
  sensitive = true
  nullable  = false
}
