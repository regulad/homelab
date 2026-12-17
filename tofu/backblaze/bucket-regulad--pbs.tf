# regulad-pbs: Proxmox Backup Server's datastore, through B2's S3 API, and
# PBS's key to it.
resource "b2_bucket" "regulad_pbs" {
  bucket_name = "regulad-pbs"
  bucket_type = "allPrivate"

  default_server_side_encryption {
    algorithm = "AES256"
    mode      = "SSE-B2"
  }

  # Keeps only the last version: a chunk PBS's garbage collection deletes is
  # hidden, then deleted a day later. Kept, every deleted chunk would still
  # take space.
  lifecycle_rules {
    file_name_prefix             = ""
    days_from_hiding_to_deleting = 1
  }
}

# The capabilities are those of the S3 operations PBS uses: it gets, puts,
# lists and deletes objects in the bucket.
resource "b2_application_key" "pbs" {
  key_name = "pbs"
  capabilities = [
    "deleteFiles", # DeleteObject and DeleteObjects: garbage collection's deletions, which hide a chunk
    "listBuckets", # HeadBucket
    "listFiles",   # ListObjectsV2: garbage collection's listing of every chunk
    "readFiles",   # GetObject, HeadObject
    "writeFiles",  # PutObject and multipart uploads
  ]
  bucket_ids = [b2_bucket.regulad_pbs.bucket_id]
}

# What PBS's S3 endpoint and datastore read, through the cloud.terraform.tf_output
# lookup. PBS addresses the bucket path-style, as restic does, and signs its
# requests for the endpoint's region.
output "pbs" {
  description = "Proxmox Backup Server's S3 endpoint, its region, the bucket, and PBS's key to it."
  sensitive   = true
  value = {
    endpoint          = local.b2_s3_host
    region            = regex("^s3\\.([^.]+)\\.backblazeb2\\.com$", local.b2_s3_host)[0]
    bucket            = b2_bucket.regulad_pbs.bucket_name
    access_key_id     = b2_application_key.pbs.application_key_id
    secret_access_key = b2_application_key.pbs.application_key
  }
}
