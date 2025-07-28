# EKS Cluster Configuration
# EKS Cluster : C'est comme le "cerveau" de ton infrastructure Kubernetes, où tu vas déployer et gérer tes applications conteneurisées.
# Il gère les nœuds, les pods, et toutes les ressources nécessaires pour faire fonctionner tes applications.
resource "aws_eks_cluster" "eks_kluster_main" {
    name = var.cluster_name
    role_arn = aws_iam_role.eks_cluster_role.arn
    version = "1.27"
    vpc_config {
        subnet_ids = concat(aws_subnet.cloud_design_public_subnet[*].id, aws_subnet.cloud_design_private_subnet[*].id)
        security_group_ids = [aws_security_group.eks_cluster_sg.id]
        endpoint_private_access = true
        endpoint_public_access = true
    }

    enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

    depends_on = [ 
        aws_iam_role_policy_attachment.eks_cluster_policy_attachment,
        aws_cloudwatch_log_group.eks_cluster_log
        # aws_security_group.eks_cluster_sg,
        # aws_iam_role.eks_node_role,
        # aws_iam_role_policy_attachment.eks_node_policy_attachment
     ]
  
  tags = {
    name = var.cluster_name
  }
}
# CloudWatch Log Group for EKS Cluster
# CloudWatch Log Group : C'est comme un journal où tu peux voir les événements et les logs de ton cluster EKS, ce qui est utile pour le débogage et la surveillance.
resource "aws_cloudwatch_log_group" "eks_cluster_log" {
    name = "/aws/eks/${var.cluster_name}-eks-cluster-logs"
    retention_in_days = 7

    
}
# EKS Node Group
# EKS Node Group : C'est comme les "ouvriers" qui exécutent les applications dans ton cluster EKS. Ils sont responsables de l'exécution des conteneurs et de la gestion des ressources.
resource "aws_eks_node_group" "eks_node_group" {
    cluster_name = aws_eks_cluster.eks_kluster_main.name
    node_group_name = "${var.cluster_name}-node-group"
    node_role_arn = aws_iam_role.eks_node_role.arn
    subnet_ids = aws_subnet.cloud_design_private_subnet[*].id
    scaling_config {
        desired_size = 2
        max_size = 4
        min_size = 1
    }

    update_config {
        max_unavailable = 1
    }

    instance_types = ["t3.medium"]
    capacity_type = "ON_DEMAND"

    depends_on = [
        aws_iam_role_policy_attachment.eks_node_policy_attachment,
        aws_iam_role_policy_attachment.eks_cni_policy_attachment,
        aws_iam_role_policy_attachment.eks_container_registry_policy_attachment
    ]

    tags = {
        Name = "${var.cluster_name}-node-group"
    }
}

#Security Group for EKS Cluster
resource "aws_security_group" "eks_cluster_sg" {
    name = "${var.cluster_name}-eks-cluster-sg"
    description = "Security group for EKS cluster"
    vpc_id = aws_vpc.cloud_design_vpc.id

    ingress {
        from_port = 443
        to_port = 443
        protocol = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }

    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]

    }

    tags = {
        Name = "${var.cluster_name}-eks-cluster-sg"
    }
  
}
resource "aws_security_group" "eks_node_sg" {
    name = "${var.cluster_name}-eks-node-sg"
    description = "Security group for EKS nodes"
    vpc_id = aws_vpc.cloud_design_vpc.id

    ingress {
        from_port = 0
        to_port = 65535
        protocol = "tcp"
        self = true
    }

    ingress {
        from_port = 443
        to_port = 443
        protocol = "tcp"
        security_groups = [aws_security_group.eks_cluster_sg.id]
    }
    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
    tags = {
        Name = "${var.cluster_name}-eks-node-sg"
    }
}