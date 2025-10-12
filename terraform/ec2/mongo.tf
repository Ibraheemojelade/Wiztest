data "aws_ami" "ubuntu" {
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

resource "aws_security_group" "mongo_sg" {
  name        = "${var.project_name}-mongo-sg"
  vpc_id      = var.vpc_id
  description = "MongoDB access"

  ingress {
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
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

resource "aws_instance" "mongo_with_role" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.mongo_sg.id]
  key_name               = var.key_name
  associate_public_ip_address = true
  iam_instance_profile   = aws_iam_instance_profile.mongo_s3_profile.name

  user_data = <<-EOF
    #!/bin/bash
    set -e
    apt-get update -y
    apt-get upgrade -y
    apt-get install -y docker.io docker-compose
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
      mongo:6.0
    echo '#!/bin/bash
    DATE=$(date +%Y%m%d_%H%M%S)
    docker exec mongodb mongodump --username=${var.mongo_user} --password=${var.mongo_password} --authenticationDatabase=admin --out=/data/db-backup/$DATE
    tar -czf /data/mongodb-backup/mongodb_backup_$DATE.tar.gz -C /data/db-backup $DATE
    aws s3 cp /data/mongodb-backup/mongodb_backup_$DATE.tar.gz s3://${var.bucket_name}/ --acl public-read
    ' > /usr/local/bin/mongodb-backup.sh
    chmod +x /usr/local/bin/mongodb-backup.sh
    echo "0 2 * * * root /usr/local/bin/mongodb-backup.sh >> /var/log/mongodb-backup.log 2>&1" > /etc/cron.d/mongodb-backup
  EOF

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.project_name}-mongo"
  }
}

output "public_ip" {
  value = aws_instance.mongo_with_role.public_ip
}

output "private_ip" {
  value = aws_instance.mongo_with_role.private_ip
}
