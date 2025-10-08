resource "aws_instance" "mongo" {
  ami           = "ami-0dba2cb6798deb6d8" # Ubuntu 20.04 (old)
  instance_type = "t3.micro"
  subnet_id     = var.subnet_id
  vpc_security_group_ids = var.vpc_security_group_ids

  key_name = "wiz-keypair" # ensure created manually or via Terraform

  user_data = <<-EOF
              #!/bin/bash
              apt-get update -y
              apt-get install -y wget gnupg
              wget -qO - https://www.mongodb.org/static/pgp/server-4.2.asc | apt-key add -
              echo "deb [ arch=amd64,arm64 ] https://repo.mongodb.org/apt/ubuntu focal/mongodb-org/4.2 multiverse" | tee /etc/apt/sources.list.d/mongodb-org-4.2.list
              apt-get update -y
              apt-get install -y mongodb-org awscli

              systemctl start mongod
              systemctl enable mongod

              # create MongoDB user
              mongo --eval 'db.createUser({user:"tasky", pwd:"weakpass", roles:[{role:"readWrite",db:"taskydb"}]})'

              # daily backup cron job
              echo "0 0 * * * root mongodump --archive=/tmp/mongo.gz && aws s3 cp /tmp/mongo.gz s3://${var.backup_bucket}/backup-\$(date +\\%F).gz --acl public-read" > /etc/cron.d/mongo_backup
              chmod 644 /etc/cron.d/mongo_backup
              systemctl restart cron
              EOF

  tags = {
    Name = "wiz-mongo-vm"
  }
}
