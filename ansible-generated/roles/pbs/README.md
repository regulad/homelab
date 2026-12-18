# pbs

Proxmox Backup Server on Debian, installed from Proxmox's `pbs-no-subscription`
repository and configured through `proxmox-backup-manager`, which reads each
setting back and changes only what differs. Its knobs are in
`defaults/main.yml`; the `pbs_servers` group's variables set them for pbs, the
homelab's one PBS, whose datastore holds gonkputer's backups.

## What it keeps

- **The S3 endpoint,** from `tofu/backblaze`'s `pbs` output: B2's S3 API, its
  region, and PBS's key to the bucket.
- **The datastore,** created once on that bucket, with its local cache at
  `pbs_datastore_path`, on a disk of its own, and its garbage collection
  schedule. Its backend and its cache's path are fixed when it is made: the
  role fails, rather than changing anything, where they differ from what is
  declared.
- **The login a Proxmox VE cluster backs up with,** its password from
  `tofu/gonkputer`'s `pbs_pve_password` output, and its role on the datastore.
- **The verify job,** which reads back each snapshot not verified within
  `pbs_verify_outdated_after` days, downloading its chunks from the bucket.
- **The email address of `root@pam`,** where PBS sends its notifications.

## Restoring

Proxmox VE encrypts each backup before it reaches PBS, with `tofu/gonkputer`'s
`pbs_encryption_key`, which its SOPS inputs hold and its `proxmox_storage_pbs`
gives the cluster. PBS keeps only what is encrypted: a restore, through this
PBS or any other, needs that key, and nothing can be restored without it.

## Rebuilding

PBS's own configuration is not backed up: pbs is left out of gonkputer's backup
job, and this role writes all of it again from the repository. The datastore's
contents stay in the bucket, under the datastore's name.

Only one PBS can use a datastore at a time. Creating one on S3 claims the
bucket with an in-use marker, so on a rebuilt pbs the role's run stops at
`Create the datastore`, refused by the marker the old instance left. Once the
old instance is gone for good, attach the datastore by hand on the new one,
under the same name, as PBS's documentation (Datastores with S3 Backend)
describes:

```sh
proxmox-backup-manager datastore create <pbs_datastore> <pbs_datastore_path> \
  --backend type=s3,client=<pbs_s3_endpoint>,bucket=<the pbs output's bucket> \
  --reuse-datastore true --overwrite-in-use true
proxmox-backup-manager datastore s3-refresh <pbs_datastore>
```

`s3-refresh` brings the datastore's contents from the bucket into the local
cache. Then run the role again: it finds the datastore and sets the rest. AIDE's
next report mails the configuration the commands wrote, once, as for any
one-off operation ([AIDE.md](../../../AIDE.md)).
