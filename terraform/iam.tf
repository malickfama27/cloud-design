
# IAM Role for EKS Cluster
#  # IAM Role for EKS Cluster : C'est comme un badge d'identification qui donne des permissions spécifiques à ton cluster EKS pour interagir avec d'autres services AWS.
#  Le cluster EKS a besoin de permissions pour faire des actions comme créer des nœuds, gérer le réseau, etc.
resource "aws_iam_role" "eks_cluster_role" {
    name = "${var.cluster_name}-eks-cluster-role"
    assume_role_policy = jsonencode({
        Version = "2012-10-17",
        Statement = [
          {
            Action = "sts:AssumeRole"
            Effect = "Allow"
            Principal = {
              Service = "eks.amazonaws.com"
            }
          }
        ]
    })

    tags = {
        Name = "${var.cluster_name}-eks-cluster-role"
    }
  
}

# IAM Role Policy Attachment for EKS Cluster
#  # IAM Role Policy Attachment for EKS Cluster : C'est comme attacher des permissions
#  spécifiques à ton badge d'identification, permettant au cluster EKS de faire des actions précises.
resource "aws_iam_role_policy_attachment" "eks_cluster_policy_attachment" {
    role       = aws_iam_role.eks_cluster_role.name
    policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  
}

# IAM Role for EKS Node Group
#  # IAM Role for EKS Node Group : C'est un autre badge d'identification
#  qui donne des permissions spécifiques aux nœuds du cluster EKS pour interagir avec d'autres services AWS.
#  Les nœuds sont les machines qui exécutent les applications dans le cluster EKS
#  et ont besoin de permissions pour faire des actions comme télécharger des images de conteneurs depuis le registre.
#  On crée un rôle IAM pour les nœuds EKS, qui est comme un badge d'identification pour les machines qui exécutent les applications dans le cluster EKS.
resource "aws_iam_role" "eks_node_role" {
    name = "${var.cluster_name}-eks-node-role"
    assume_role_policy = jsonencode({
        Version = "2012-10-17",
        Statement = [
          {
            Action = "sts:AssumeRole"
            Effect = "Allow"
            Principal = {
              Service = "ec2.amazonaws.com"
            }
          }
        ]
    })

    tags = {
        Name = "${var.cluster_name}-eks-node-role"
    }
  
}

#👉 Permet aux nœuds de s’enregistrer dans le cluster EKS, et de parler avec le contrôle EKS.
resource "aws_iam_role_policy_attachment" "eks_node_policy_attachment" {
    role       = aws_iam_role.eks_node_role.name
    policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  
}
#👉 Permet de gérer le réseau entre les pods (CNI = Container Network Interface).
resource "aws_iam_role_policy_attachment" "eks_cni_policy_attachment" {
    role       = aws_iam_role.eks_node_role.name
    policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  
}

#👉 Permet de télécharger des images Docker depuis Amazon ECR (Elastic Container Registry).
resource "aws_iam_role_policy_attachment" "eks_container_registry_policy_attachment" {
    role       = aws_iam_role.eks_node_role.name
    policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  
}