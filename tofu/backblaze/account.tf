# account: the account's S3 endpoint, which names its region. Every bucket's
# S3 clients reach it there.
data "b2_account_info" "this" {}
