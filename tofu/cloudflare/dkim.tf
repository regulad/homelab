# DKIM: the keys mail's Rspamd signs and ARC-seals with in each zone it
# receives for, generated here (AGENTS.md's Generated secrets), and their TXT
# records. The dkim_keys output hands mail each zone's current key.
#
# A key is named by its selector, mail<date it was made>, so a rotation adds a
# selector instead of replacing a key: apply here to publish the new key, apply
# mail to sign with it, then, once mail's queue holds nothing signed with the
# old key, remove the old selector here, which deletes its key and record.

locals {
  # Each zone's selectors, oldest first. mail signs with the last.
  dkim_selectors = {
    (cloudflare_zone.regulad_xyz.name)        = ["mail20261203"]
    (cloudflare_zone.nefumllc_com.name)       = ["mail20261203"]
    (cloudflare_zone.regulad_net.name)        = ["mail20261203"]
    (cloudflare_zone.doppelgangerhq_com.name) = ["mail20261203"]
  }

  # Every key, by "<zone>/<selector>".
  dkim_keys = merge([
    for zone, selectors in local.dkim_selectors : {
      for selector in selectors : "${zone}/${selector}" => { zone = zone, selector = selector }
    }
  ]...)

  # Each key's record: the public key's DER in base64, the PEM's body.
  dkim_records = {
    for key, private_key in tls_private_key.dkim : key => "v=DKIM1; k=rsa; p=${join("", [
      for line in split("\n", trimspace(private_key.public_key_pem)) : line if !startswith(line, "-----")
    ])}"
  }
}

resource "tls_private_key" "dkim" {
  for_each = local.dkim_keys

  algorithm = "RSA"
  rsa_bits  = 2048
}

# A TXT string holds at most 255 characters, so the record is cut into strings
# of 255, as the zones' other DKIM records are.
resource "cloudflare_dns_record" "dkim" {
  for_each = local.dkim_keys

  name    = "${each.value.selector}._domainkey.${each.value.zone}"
  zone_id = local.mail_zones[each.value.zone]
  type    = "TXT"
  content = join(" ", [for chunk in regexall(".{1,255}", local.dkim_records[each.key]) : "\"${chunk}\""])
  ttl     = 1 # Automatic
}
