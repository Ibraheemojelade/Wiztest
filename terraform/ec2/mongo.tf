variable "vpc_id" {}
variable "subnet_id" {}
variable "instance_type" {}
variable "key_name" {}
variable "project_name" {}
variable "mongo_user" {}
variable "mongo_password" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Ubuntu
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-focal-20.04-amd64-server-*"]
  }
}

data "aws_vpc" "selected" {
  id = var.vpc_id
}

resource "aws_security_group" "mongo_sg" {
  name        = "${var.project_name}-mongo-sg"
  vpc_id      = var.vpc_id
  description = "Allow MongoDB and SSH"

  ingress {
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block] # Kubernetes/VPC access
  }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # Public SSH
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-mongo-sg"
  }
}

resource "aws_instance" "mongo" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.mongo_sg.id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  user_data = <<-EOF
              #!/bin/bash
              set -e
              exec > >(tee /var/log/user-data.log)
              exec 2>&1

              apt-get update -y
              apt-get upgrade -y
              apt-get install -y docker.io docker-compose curl gnupg

              systemctl enable docker
              systemctl start docker
              usermod -aG docker ubuntu

              mkdir -p /data/mongodb /data/mongodb-backup
              chmod 777 /data/mongodb /data/mongodb-backup

              docker run -d \
                --name mongodb \
                --restart always \
                -p 27017:27017 \
                -v /data/mongodb:/data/db \
                -e MONGO_INITDB_ROOT_USERNAME=${var.mongo_user} \
                -e MONGO_INITDB_ROOT_PASSWORD=${var.mongo_password} \
                mongo:5.0

              # Backup script
              cat > /usr/local/bin/mongodb-backup.sh << 'BACKUP_SCRIPT'
              #!/bin/bash
              BACKUP_DIR="/data/mongodb-backup"
              DATE=$(date +%Y%m%d_%H%M%S)
              BACKUP_NAME="mongodb_backup_$DATE"

              docker exec mongodb mongodump \
                --username=${var.mongo_user} \
                --password=${var.mongo_password} \
                --authenticationDatabase=admin \
                --out=/data/db-backup/$BACKUP_NAME

              docker cp mongodb:/data/db-backup/$BACKUP_NAME $BACKUP_DIR/
              cd $BACKUP_DIR
              tar -czf $BACKUP_NAME.tar.gz $BACKUP_NAME
              rm -rf $BACKUP_NAME

              # Keep last 7 days
              find $BACKUP_DIR -name "mongodb_backup_*.tar.gz" -mtime +7 -delete

              echo "Backup completed: $BACKUP_NAME.tar.gz"
              BACKUP_SCRIPT

              chmod +x /usr/local/bin/mongodb-backup.sh
              echo "0 2 * * * root /usr/local/bin/mongodb-backup.sh >> /var/log/mongodb-backup.log 2>&1" > /etc/cron.d/mongodb-backup
              EOF

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name        = "${var.project_name}-mongo"
    Environment = var.project_name
  }
}

output "public_ip" {
  value = aws_instance.mongo.public_ip
}

output "private_ip" {
  value = aws_instance.mongo.private_ip
}

output "mongo_connection_string" {
  value     = "mongodb://${var.mongo_user}:${var.mongo_password}@${aws_instance.mongo.private_ip}:27017/admin"
  sensitive = true
}
