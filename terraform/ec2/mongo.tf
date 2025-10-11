variable "vpc_id" {}
variable "subnet_id" {}
variable "instance_type" {}
variable "key_name" {}
variable "project_name" {}
variable "mongo_user" {}
variable "mongo_password" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

# Get VPC CIDR block for security group
data "aws_vpc" "selected" {
  id = var.vpc_id
}

resource "aws_security_group" "mongo_sg" {
  name        = "${var.project_name}-mongo-sg"
  vpc_id      = var.vpc_id
  description = "Allow MongoDB access"
  
  # Allow MongoDB from VPC only (more secure)
  ingress {
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
    description = "MongoDB from VPC"
  }
  
  # Uncomment this if you need MongoDB access from specific external IP
  ingress {
   from_port   = 27017
   to_port     = 27017
   protocol    = "tcp"
   cidr_blocks = ["0.0.0.0/0"]
   description = "MongoDB"
   }
  
  # Allow SSH access (optional, add your IP)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]  # Change to your IP for better security
    description = "SSH access"
  }
  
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
              
              # Log all output
              exec > >(tee /var/log/user-data.log)
              exec 2>&1
              
              echo "Starting Docker and MongoDB installation..."
              
              # Update system
              apt-get update -y
              apt-get upgrade -y
              
              # Install Docker
              apt-get install -y docker.io docker-compose
              
              # Start and enable Docker
              systemctl start docker
              systemctl enable docker
              
              # Add ubuntu user to docker group
              usermod -aG docker ubuntu
              
              # Create MongoDB data directory
              mkdir -p /data/mongodb
              chmod 777 /data/mongodb
              
              # Create MongoDB backup directory
              mkdir -p /data/mongodb-backup
              chmod 777 /data/mongodb-backup
              
              # Wait for Docker to be ready
              sleep 5
              
              # Run MongoDB container
              docker run -d \
                --name mongodb \
                --restart always \
                -p 27017:27017 \
                -v /data/mongodb:/data/db \
                -e MONGO_INITDB_ROOT_USERNAME=${var.mongo_user} \
                -e MONGO_INITDB_ROOT_PASSWORD=${var.mongo_password} \
                mongo:7.0
              
              # Wait for MongoDB to be ready
              echo "Waiting for MongoDB to start..."
              sleep 15
              
              # Create backup script
              cat > /usr/local/bin/mongodb-backup.sh << 'BACKUP_SCRIPT'
              #!/bin/bash
              BACKUP_DIR="/data/mongodb-backup"
              DATE=$(date +%Y%m%d_%H%M%S)
              BACKUP_NAME="mongodb_backup_$DATE"
              
              # Create backup
              docker exec mongodb mongodump \
                --username=${var.mongo_user} \
                --password=${var.mongo_password} \
                --authenticationDatabase=admin \
                --out=/data/db-backup/$BACKUP_NAME
              
              # Copy backup from container to host
              docker cp mongodb:/data/db-backup/$BACKUP_NAME $BACKUP_DIR/
              
              # Compress backup
              cd $BACKUP_DIR
              tar -czf $BACKUP_NAME.tar.gz $BACKUP_NAME
              rm -rf $BACKUP_NAME
              
              # Keep only last 7 days of backups
              find $BACKUP_DIR -name "mongodb_backup_*.tar.gz" -mtime +7 -delete
              
              echo "Backup completed: $BACKUP_NAME.tar.gz"
              BACKUP_SCRIPT
              
              # Make backup script executable
              chmod +x /usr/local/bin/mongodb-backup.sh
              
              # Add daily backup cron job (runs at 2 AM)
              echo "0 2 * * * root /usr/local/bin/mongodb-backup.sh >> /var/log/mongodb-backup.log 2>&1" > /etc/cron.d/mongodb-backup
              
              # Install mongosh for local access
              curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | \
                gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor
              
              echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | \
                tee /etc/apt/sources.list.d/mongodb-org-7.0.list
              
              apt-get update -y
              apt-get install -y mongodb-mongosh
              
              echo "Installation completed!"
              echo "MongoDB is running on port 27017"
              echo "Backup script available at: /usr/local/bin/mongodb-backup.sh"
              echo "Backups stored in: /data/mongodb-backup"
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
