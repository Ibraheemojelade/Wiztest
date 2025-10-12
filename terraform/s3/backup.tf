resource "aws_s3_bucket" "backup_bucket" {
  bucket = "tasky-dev-backup20251011113915751800000002"

  # Remove ACL to avoid public access issues
  # acl = "public-read"

  tags = {
    Name        = "tasky-dev-backup-bucket"
    Environment = "dev"
  }
}

# Optional: enforce private access explicitly
resource "aws_s3_bucket_public_access_block" "backup_bucket" {
  bucket = aws_s3_bucket.backup_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
