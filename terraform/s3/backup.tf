variable "bucket_prefix" {
  default = "tasky-dev-backup"
}

resource "aws_s3_bucket" "backup_bucket" {
  bucket_prefix = var.bucket_prefix
  force_destroy = true

  tags = {
    Name        = "${var.bucket_prefix}-bucket"
    Environment = "dev"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backup_lifecycle" {
  bucket = aws_s3_bucket.backup_bucket.id

  rule {
    id     = "expire-old"
    status = "Enabled"

    filter {}
    expiration {
      days = 30
    }
  }
}

# Public read & list policy
resource "aws_s3_bucket_policy" "public_policy" {
  bucket = aws_s3_bucket.backup_bucket.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect    = "Allow",
        Principal = "*",
        Action    = ["s3:GetObject", "s3:ListBucket"],
        Resource  = [
          "arn:aws:s3:::${aws_s3_bucket.backup_bucket.id}",
          "arn:aws:s3:::${aws_s3_bucket.backup_bucket.id}/*"
        ]
      }
    ]
  })
}

output "bucket_name" {
  value = aws_s3_bucket.backup_bucket.bucket
}
