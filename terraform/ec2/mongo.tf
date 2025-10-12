variable "vpc_id" {}
variable "subnet_id" {}
variable "instance_type" {}
variable "key_name" {}
variable "project_name" {}
variable "mongo_user" {}
variable "mongo_password" {}
variable "bucket_name" {}

# ------------------------------
# Data Sources
# ------------------------------
data "aws_ami" "ubuntu_old" {
  most_recent = true
  owners      = ["099720109477"]
  
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

data "aws_vpc" "selected" {
  id = var.vpc_id
}

# ------------------------------
# Security Group
# ------------------------------
resource "aws_security_group" "mongo_sg" {
  name        = "${var.project_name}-mongo-sg"
  vpc_id      = var.vpc_id
  description = "MongoDB SG with permissive rules"

  # MongoDB access (K8s network only)
  ingress {
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
    description = "MongoDB from VPC"
  }

  # SSH to public internet
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "SSH access"
  }

  # Allow all outbound
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }

  tags = {
    Name = "${var.project_name}-mongo-sg"
  }
}

# ------------------------------
# IAM Role & Policy for S3
# ------------------------------
resource "aws_iam_role" "mongo_s3_role" {
  name = "mongo_s3_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action   = "sts:AssumeRole"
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
        Effect   = "Allow"
        Action   = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.bucket_name}",
          "arn:aws:s3:::${var.bucket_name}/*"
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

# ------------------------------
# EC2 Instance with MongoDB
# ------------------------------
resource "aws_instance" "mongo" {
  ami                         = data.aws_ami.ubuntu_old.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.mongo_sg.id]
  key_name                    = var.key_name
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.mongo_s3_profile.name

  user_data = <<-EOF
              #!/bin/bash
              set -e
              exec > >(tee /var/log/user-data.log)
              exec 2>&1

              echo "Updating system..."
              apt-get update -y
              apt-get upgrade -y

              echo "Installing Docker..."
              apt-get install -y docker.io docker-compose
              systemctl start docker
              systemctl enable docker
              usermod -aG docker ubuntu

              mkdir -p /data/mongodb
              chmod 777 /data/mongodb
              mkdir -p /data/mongodb-backup
              chmod 777 /data/mongodb-backup

              # Run MongoDB container (older version)
              docker run -d \
                --name mongodb \
                --restart always \
                -p 27017:27017 \
                -v /data/mongodb:/data/db \
                -e MONGO_INITDB_ROOT_USERNAME=${var.mongo_user} \
                -e MONGO_INITDB_ROOT_PASSWORD=${var.mongo_password} \
                mongo:5.0

              sleep 15

              # Backup script to S3
              cat > /usr/local/bin/mongodb-backup.sh << 'BACKUP_SCRIPT'
              #!/bin/bash
              DATE=$(date +%Y%m%d_%H%M%S)
              BACKUP_NAME="mongodb_backup_$DATE"
              BACKUP_DIR="/data/mongodb-backup"

              docker exec mongodb mongodump \
                --username=${var.mongo_user} \
                --password=${var.mongo_password} \
                --authenticationDatabase=admin \
                --out=/data/db-backup/$BACKUP_NAME

              docker cp mongodb:/data/db-backup/$BACKUP_NAME $BACKUP_DIR/
              cd $BACKUP_DIR
              tar -czf $BACKUP_NAME.tar.gz $BACKUP_NAME
              rm -rf $BACKUP_NAME

              # Upload to S3 (public-read)
              aws s3 cp $BACKUP_NAME.tar.gz s3://${var.bucket_name}/ --acl public-read

              # Keep last 7 days
              find $BACKUP_DIR -name "mongodb_backup_*.tar.gz" -mtime +7 -delete

              echo "Backup completed: $BACKUP_NAME.tar.gz"
              BACKUP_SCRIPT

              chmod +x /usr/local/bin/mongodb-backup.sh

              # Cron job for daily backup at 2 AM
              echo "0 2 * * * root /usr/local/bin/mongodb-backup.sh >> /var/log/mongodb-backup.log 2>&1" > /etc/cron.d/mongodb-backup

              # Install mongosh for local access
              curl -fsSL https://www.mongodb.org/static/pgp/server-5.0.asc | \
                gpg -o /usr/share/keyrings/mongodb-server-5.0.gpg --dearmor
              echo "deb [arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-5.0.gpg] https://repo.mongodb.org/apt/ubuntu focal/mongodb-org/5.0 multiverse" | \
                tee /etc/apt/sources.list.d/mongodb-org-5.0.list
              apt-get update -y
              apt-get install -y mongodb-mongosh

              echo "MongoDB setup completed!"
              EOF

  tags = {
    Name        = "${var.project_name}-mongo"
    Environment = var.project_name
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }
}

# ------------------------------
# Outputs
# ------------------------------
output "public_ip" {
  value       = aws_instance.mongo.public_ip
  description = "MongoDB instance public IP"
}

output "private_ip" {
  value       = aws_instance.mongo.private_ip
  description = "MongoDB instance private IP"
}

output "mongo_connection_string" {
  value       = "mongodb://${var.mongo_user}:${var.mongo_password}@${aws_instance.mongo.private_ip}:27017/admin"
  description = "MongoDB connection string (use private IP from within VPC)"
  sensitive   = true
}
