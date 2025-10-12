variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name prefix"
  type        = string
  default     = "tasky"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "vpc_id" {
  description = "VPC ID for EC2 / EKS"
  type        = string
  default     = ""
}

variable "private_subnets" {
  description = "Private subnets for EKS"
  type        = list(string)
  default     = []
}
