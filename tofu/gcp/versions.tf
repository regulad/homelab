# tflint-ignore-file: terraform_required_version
# OpenTofu's own version constraint. Since 1.12, OpenTofu reads required_version
# in a .tf file as its predecessor's and ignores it; it enforces this block.
language {
  compatible_with {
    opentofu = "~> 1.13.1"
  }
}

terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "= 8.10.0"
    }
    # The beta-only resources: Firebase's project and Hosting site.
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "= 8.10.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "= 4.4.2"
    }
  }
}
