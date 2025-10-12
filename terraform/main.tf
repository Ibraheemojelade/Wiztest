terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.45.0, < 6.0.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = ">= 4.0.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.0"
    }
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = ">= 2.0.0"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.2.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# -------------------------------
# VPC Module
# -------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.5.2"

  name = "${var.project_name}-${var.environment}-vpc"
  cidr = "10.0.0.0/16"

  azs             = ["${var.region}a", "${var.region}b"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets = ["10.0.3.0/24", "10.0.4.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true

  tags = {
    Environment = var.environment
    Project     = var.project_name
  }
}

# -------------------------------
# S3 Backup
# -------------------------------
module "backup" {
  source        = "./s3"
  bucket_prefix = "${var.project_name}-${var.environment}-backup"
}

# -------------------------------
# MongoDB EC2
# -------------------------------
module "mongo" {
  source        = "./ec2"
  vpc_id        = module.vpc.vpc_id
  subnet_id     = module.vpc.public_subnets[0]
  instance_type = "t3.micro"
  key_name      = "tasky-key"
  project_name  = var.project_name
  mongo_user    = "tasky"
  mongo_password = "f3534hbdw3"
  bucket_name   = module.backup.bucket_name
}

# -------------------------------
# EKS Cluster
# -------------------------------
module "eks" {
  source          = "./eks"
  cluster_name    = "${var.project_name}-${var.environment}-eks"
  vpc_id          = module.vpc.vpc_id
  private_subnets = module.vpc.private_subnets
  environment     = var.environment
  project_name    = var.project_name
}

# -------------------------------
# Outputs
# -------------------------------
output "mongo_public_ip" {
  value = module.mongo.public_ip
}

output "mongo_private_ip" {
  value = module.mongo.private_ip
}

output "backup_bucket" {
  value = module.backup.bucket_name
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}
