resource "aws_iam_role" "eks_admin_role" {
  name = "wiz-eks-admin-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action = "sts:AssumeRole"
    }]
  })
}

# overly permissive policy
resource "aws_iam_policy_attachment" "admin_attach" {
  name       = "wiz-admin-attach"
  roles      = [aws_iam_role.eks_admin_role.name]
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

