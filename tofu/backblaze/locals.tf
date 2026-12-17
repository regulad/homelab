locals {
  # The account's S3 endpoint, without its scheme: s3.<region>.backblazeb2.com.
  b2_s3_host = trimprefix(data.b2_account_info.this.s3_api_url, "https://")
}
