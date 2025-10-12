# IAM Role for EC2 to write backups to S3
resource "aws_iam_role" "mongo_s3_role" {
  name               = "mongo-s3-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# Policy allowing full access to backup bucket
resource "aws_iam_policy" "mongo_s3_policy" {
  name        = "mongo-s3-policy"
  description = "Allow EC2 to write MongoDB backups to S3"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action   = ["s3:PutObject", "s3:GetObject", "s3:ListBucket"]
        Effect   = "Allow"
        Resource = [
          "${aws_s3_bucket.backup_bucket.arn}",
          "${aws_s3_bucket.backup_bucket.arn}/*"
        ]
      }
    ]
  })
}

# Attach policy to role
resource "aws_iam_role_policy_attachment" "attach_mongo_s3_policy" {
  role       = aws_iam_role.mongo_s3_role.name
  policy_arn = aws_iam_policy.mongo_s3_policy.arn
}

# Instance profile for EC2
resource "aws_iam_instance_profile" "mongo_s3_profile" {
  name = "mongo-s3-profile"
  role = aws_iam_role.mongo_s3_role.name
}
