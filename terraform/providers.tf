terraform {
    required_version = ">= 1.0"
    required_providers {
        aws = {
        source  = "hashicorp/aws"
        version = "~> 5.0"
        }

        kubernetes = {
        source = "hashicorp/kubernetes"
        version = ">= 2.0"
        }

        helm = {
        source  = "hashicorp/helm"
        version = ">= 2.0"
        }
    }
    
}

provider "aws" {
    region = var.region
  
}
# Kubernetes provider configuration

data "aws_eks_cluster" "cluster_main" {
    name =  aws_eks_cluster.eks_kluster_main.name
}

data "aws_eks_cluster_auth" "cluster_auth_main" {
    name = aws_eks_cluster.eks_kluster_main.name
}
provider "kubernetes" {
    host                   = data.aws_eks_cluster.cluster_main.endpoint
    token                  = data.aws_eks_cluster_auth.cluster_auth_main.token
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.cluster_main.certificate_authority[0].data)
  
}
provider "helm" {
    kubernetes = {
        host                   = data.aws_eks_cluster.cluster_main.endpoint
        token                  = data.aws_eks_cluster_auth.cluster_auth_main.token
        cluster_ca_certificate = base64decode(data.aws_eks_cluster.cluster_main.certificate_authority[0].data)
    }
  
}