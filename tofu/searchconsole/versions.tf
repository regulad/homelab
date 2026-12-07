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
    # The Site Verification API's resources, at tofu/gcp's version.
    google = {
      source  = "hashicorp/google"
      version = "= 8.10.0"
    }
    # The verification records only, at tofu/cloudflare's version; README.md
    # says why they are here.
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "= 5.28.1"
    }
  }
}
