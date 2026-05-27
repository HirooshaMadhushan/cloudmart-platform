variable "environment" { type = string }
variable "aws_region" { type = string; default = "us-east-1" }
variable "kubernetes_version" { type = string; default = "1.29" }
variable "node_instance_type" { type = string; default = "t3.medium" }
variable "eks_desired_nodes" { type = number; default = 2 }
variable "eks_min_nodes" { type = number; default = 2 }
variable "eks_max_nodes" { type = number; default = 6 }
variable "public_subnet_ids" { type = list(string) }
variable "private_app_subnet_ids" { type = list(string) }
variable "cluster_sg_id" { type = string }
