resource "aws_s3_bucket" "backup_bucket" {
  bucket = "wiz-lab-backups-${random_id.suffix.hex}"
  acl    = "public-read"

  tags = {
    Project = "wiz-tech-exercise"
  }
}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket_public_access_block" "public_block" {
  bucket = aws_s3_bucket.backup_bucket.id

  block_public_acls       = false
  ignore_public_acls      = false
  block_public_policy     = false
  restrict_public_buckets = false
}

output "backup_bucket" {
  value = aws_s3_bucket.backup_bucket.bucket
}
