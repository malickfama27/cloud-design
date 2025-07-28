
# Outputs
output "cluster_id" {
  description = "EKS cluster ID"
  value       = aws_eks_cluster.eks_kluster_main.id
}

output "cluster_arn" {
  description = "EKS cluster ARN"
  value       = aws_eks_cluster.eks_kluster_main.arn
}

output "cluster_endpoint" {
  description = "Endpoint for EKS control plane"
  value       = aws_eks_cluster.eks_kluster_main.endpoint
}

output "cluster_security_group_id" {
  description = "Security group ID attached to the EKS cluster"
  value       = aws_eks_cluster.eks_kluster_main.vpc_config[0].cluster_security_group_id
}

output "cluster_oidc_issuer_url" {
  description = "The URL on the EKS cluster OIDC Issuer"
  value       = aws_eks_cluster.eks_kluster_main.identity[0].oidc[0].issuer
}

output "cluster_version" {
  description = "The Kubernetes version for the EKS cluster"
  value       = aws_eks_cluster.eks_kluster_main.version
}

output "cluster_platform_version" {
  description = "Platform version for the EKS cluster"
  value       = aws_eks_cluster.eks_kluster_main.platform_version
}

output "cluster_status" {
  description = "Status of the EKS cluster"
  value       = aws_eks_cluster.eks_kluster_main.status
}

output "node_groups" {
  description = "EKS node groups"
  value       = aws_eks_node_group.eks_node_group.arn
}

output "ecr_repository_urls" {
  description = "ECR repository URLs"
  value = {
    for repo in aws_ecr_repository.ecr_repositories : repo.name => repo.repository_url
  }
}

output "rds_endpoints" {
  description = "RDS instance endpoints"
  value = {
    inventory = aws_db_instance.cloud_design_rds_instance_inventory.endpoint
    billing   = aws_db_instance.cloud_design_rds_instance_billing.endpoint
    
  }
}

# output "rabbitmq_endpoint" {
#   description = "RabbitMQ broker endpoint"
#   value       = aws_mq_broker.cloud_design_amazon_mq_broker_rabbitmq.instances[0].endpoints[0]
# }

# output "cognito_user_pool_id" {
#   description = "Cognito User Pool ID"
#   value       = aws_cognito_user_pool.cloud_design_user_pool.id
# }

# output "cognito_user_pool_client_id" {
#   description = "Cognito User Pool Client ID"
#   value       = aws_cognito_user_pool_client.cloud_design_user_pool_client.id
# }

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.cloud_design_vpc.id
}

output "private_subnets" {
  description = "Private subnet IDs"
  value       = aws_subnet.cloud_design_private_subnet[*].id
}

output "public_subnets" {
  description = "Public subnet IDs"
  value       = aws_subnet.cloud_design_public_subnet[*].id
}

output "region" {
  description = "AWS region"
  value       = var.region
}
data "aws_caller_identity" "current" {}

output "account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id

}
# output "rabbitmq_password" {
#   value     = random_password.rabbitmq_password.result
#   sensitive = true
# }

output "rds_passwords" {
  value     = random_password.db_password
  sensitive = true
}
