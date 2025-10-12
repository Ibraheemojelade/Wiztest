resource "aws_iam_role" "mongo_s3_role" {
  name = "mongo_s3_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_policy" "mongo_s3_policy" {
  name        = "mongo_s3_policy"
  description = "Allow MongoDB instance to access S3 bucket for backups"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.backup_bucket.arn,
          "${aws_s3_bucket.backup_bucket.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_mongo_s3_policy" {
  role       = aws_iam_role.mongo_s3_role.name
  policy_arn = aws_iam_policy.mongo_s3_policy.arn
}

resource "aws_iam_instance_profile" "mongo_s3_profile" {
  name = "mongo_s3_profile"
  role = aws_iam_role.mongo_s3_role.name
}
