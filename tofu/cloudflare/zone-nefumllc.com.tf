# nefumllc.com: the zone, its DNSSEC and its DNS records, on a new zone's settings.

resource "cloudflare_zone" "nefumllc_com" {
  name    = "nefumllc.com"
  account = { id = local.account_id }

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# Cloudflare Registrar, the domain's registrar, publishes the DS record.
resource "cloudflare_zone_dnssec" "nefumllc_com" {
  zone_id = cloudflare_zone.nefumllc_com.id
  status  = "active"
}

resource "cloudflare_dns_record" "nefumllc_com_mx" {
  name     = cloudflare_zone.nefumllc_com.name
  zone_id  = cloudflare_zone.nefumllc_com.id
  type     = "MX"
  content  = cloudflare_dns_record.regulad_xyz_mail_a.name
  priority = 10
  ttl      = 1 # Automatic

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "nefumllc_com_txt_google" {
  name    = cloudflare_zone.nefumllc_com.name
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"google-site-verification=hQyvf-Z1djhMURNpcDaeLR_UtQvTK-9N3KhxZi0HgeE\""
  ttl     = 3600

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "nefumllc_com_txt_spf" {
  name    = cloudflare_zone.nefumllc_com.name
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=spf1 mx include:rp.oracleemaildelivery.com -all\""
  ttl     = 1 # Automatic

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "nefumllc_com_dmarc_txt" {
  name    = "_dmarc.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; rua=mailto:394ae14f9ebd41ac83232b8ef521789d@dmarc-reports.cloudflare.net\""
  ttl     = 1 # Automatic

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# nefumllc.com's former DKIM key, under selector mail, published until mail
# holds nothing signed with it (dkim.tf has the current one).
resource "cloudflare_dns_record" "nefumllc_com_mail_domainkey_txt" {
  name    = "mail._domainkey.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEApVj/pHNnnP0eXbgGKll1bO9RcNnY0Ajic+4PgOy3tjU1ZTCKlvdNThyT9LApdVqfXRjkGyG7NuqaJ02QiTuO2Hl1I6L50plOxubQOvrSF1GhCqBRBoGaYGAi1Pe0o+pt5mEuLtvfqjKIDZv5demsaSjUVfDv7hdJrTaDymBcv2RJR35oG5EZKjAzQZ9W+Xn96\" \"wcWDwhBCoie2vkKHQ6KvlB6zm/C6kAk/XoOwEInsY11h/lt61nFKAAq9etx/dHlG8EN71xN7jMU2i8LNtGLTI5Xc53Y1Z6+NOObJ0hTtZsKjCBZLOHdnRGEwLCjWygp8/21YPSao/YEXhVMgwKy3wIDAQAB\""
  ttl     = 1 # Automatic

  # The following exists as an artifact of import from the imperative setup.
  lifecycle {
    prevent_destroy = true
  }
}

# The policy the mta-sts Worker serves at mta-sts.nefumllc.com, by its id.
resource "cloudflare_dns_record" "nefumllc_com_mta_sts_txt" {
  name    = "_mta-sts.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=STSv1; id=${local.mta_sts_policy_id}\""
  ttl     = 1 # Automatic

  depends_on = [cloudflare_workers_custom_domain.mta_sts]
}

resource "cloudflare_dns_record" "nefumllc_com_smtp_tls_txt" {
  name    = "_smtp._tls.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=TLSRPTv1; rua=mailto:${local.tls_rpt_address}\""
  ttl     = 1 # Automatic
}

resource "cloudflare_dns_record" "nefumllc_com_email_dkim_cname" {
  name    = trimsuffix(data.terraform_remote_state.oracle.outputs.email_dkim[cloudflare_zone.nefumllc_com.name].name, ".")
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "CNAME"
  content = data.terraform_remote_state.oracle.outputs.email_dkim[cloudflare_zone.nefumllc_com.name].target
  ttl     = 1 # Automatic
}

# RFC 6186/8314: where mail clients find IMAP and submission, each over TLS,
# on mail's host.
resource "cloudflare_dns_record" "nefumllc_com_imaps_tcp_srv" {
  name     = "_imaps._tcp.${cloudflare_zone.nefumllc_com.name}"
  zone_id  = cloudflare_zone.nefumllc_com.id
  type     = "SRV"
  priority = 10
  ttl      = 1 # Automatic

  data = {
    priority = 10
    weight   = 10
    port     = 993 # IMAP over implicit TLS
    target   = cloudflare_dns_record.regulad_xyz_mail_a.name
  }
}

resource "cloudflare_dns_record" "nefumllc_com_submissions_tcp_srv" {
  name     = "_submissions._tcp.${cloudflare_zone.nefumllc_com.name}"
  zone_id  = cloudflare_zone.nefumllc_com.id
  type     = "SRV"
  priority = 10
  ttl      = 1 # Automatic

  data = {
    priority = 10
    weight   = 10
    port     = 465 # submission over implicit TLS
    target   = cloudflare_dns_record.regulad_xyz_mail_a.name
  }
}

resource "cloudflare_dns_record" "nefumllc_com_submission_tcp_srv" {
  name     = "_submission._tcp.${cloudflare_zone.nefumllc_com.name}"
  zone_id  = cloudflare_zone.nefumllc_com.id
  type     = "SRV"
  priority = 10
  ttl      = 1 # Automatic

  data = {
    priority = 10
    weight   = 10
    port     = 587 # submission with STARTTLS
    target   = cloudflare_dns_record.regulad_xyz_mail_a.name
  }
}

# Every name under the zone that has no records of its own: a wildcard answers
# only such names. The AAAA is proxied for the redirect Worker's route, which
# sends them to regulad.net. They send and receive no mail, as M3AAWG's
# practice for parked domains has it: RFC 7505's null MX, which turns mail for
# them away at once rather than leaving senders to retry against the AAAA, and
# an SPF policy that authorizes no host.
resource "cloudflare_dns_record" "nefumllc_com_wildcard_aaaa" {
  name    = "*.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "AAAA"
  content = "100::" # RFC 6666's discard prefix: no origin serves the name
  ttl     = 1       # Automatic
  proxied = true
}

resource "cloudflare_dns_record" "nefumllc_com_wildcard_mx" {
  name     = "*.${cloudflare_zone.nefumllc_com.name}"
  zone_id  = cloudflare_zone.nefumllc_com.id
  type     = "MX"
  content  = "." # Null MX: accepts no mail
  priority = 0
  ttl      = 1 # Automatic
}

resource "cloudflare_dns_record" "nefumllc_com_wildcard_txt" {
  name    = "*.${cloudflare_zone.nefumllc_com.name}"
  zone_id = cloudflare_zone.nefumllc_com.id
  type    = "TXT"
  content = "\"v=spf1 -all\""
  ttl     = 1 # Automatic
}
