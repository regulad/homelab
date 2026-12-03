# OpenTofu authenticates as Parker with an API signing key. His user OCID and
# the private key come from provider.sops.env (OCI_USER_OCID and
# OCI_PRIVATE_KEY), which sourcing prepare.sh exports with the key's
# fingerprint (OCI_FINGERPRINT), computed from the key, so the key never
# reaches .terraform/ or a saved plan.
# Deleting the key from his user in the OCI console revokes it.
provider "oci" {
  auth         = "ApiKey"
  tenancy_ocid = var.tenancy_ocid
  region       = "us-ashburn-1"
}
