resource "aws_iam_role" "mongo_s3_role" {
  name = "${var.project_name}-mongo-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_policy" "mongo_s3_policy" {
  name   = "${var.project_name}-mongo-s3-policy"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action   = ["s3:PutObject", "s3:GetObject", "s3:ListBucket"]
      Effect   = "Allow"
      Resource = ["arn:aws:s3:::${var.bucket_name}", "arn:aws:s3:::${var.bucket_name}/*"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "attach_mongo_s3_policy" {
  role       = aws_iam_role.mongo_s3_role.name
  policy_arn = aws_iam_policy.mongo_s3_policy.arn
}

resource "aws_iam_instance_profile" "mongo_s3_profile" {
  name = "${var.project_name}-mongo-s3-profile"
  role = aws_iam_role.mongo_s3_role.name
}
