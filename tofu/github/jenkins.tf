# Jenkins's Generic Webhook Trigger, which the webhooks this root points at
# Jenkins deliver to: its endpoint, from Jenkins's address as ansible-generated
# declares it, and the secret GitHub signs each delivery with. Jenkins refuses
# every delivery to the trigger whose signature that secret does not verify,
# as its configuration as code's whitelist says, and reads the secret from the
# generic_webhook_secret output. Replacing it rotates it: apply this workspace,
# then site.yml --tags host_files --limit jenkins.regulad.internal.
locals {
  jenkins_host = "jenkins.regulad.internal"
  jenkins      = yamldecode(file("${path.module}/../../ansible-generated/inventory/host_vars/${local.jenkins_host}/main.yml"))

  # A delivery's token, a query parameter, names the jobs it triggers: those
  # whose trigger declares the same token.
  generic_webhook_trigger_url = "${local.jenkins.jenkins_public_url}generic-webhook-trigger/invoke"
}

resource "random_password" "generic_webhook" {
  length  = 32
  special = false

  lifecycle {
    enabled = local.personal
  }
}

output "generic_webhook_secret" {
  value     = local.personal ? random_password.generic_webhook.result : null
  sensitive = true
}
