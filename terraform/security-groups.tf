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
# # Ajoutez ces règles à votre security group EKS nodes
# resource "aws_security_group_rule" "eks_nodes_to_rabbitmq_5672" {
#   type                     = "egress"
#   from_port                = 5672
#   to_port                  = 5672
#   protocol                 = "tcp"
#   source_security_group_id = aws_security_group.cloud_design_rabbitmq_sg.id
#   security_group_id        = aws_security_group.eks_node_sg.id
#   description              = "Allow EKS nodes to access RabbitMQ AMQP"
# }

# resource "aws_security_group_rule" "eks_nodes_to_rabbitmq_5671" {
#   type                     = "egress"
#   from_port                = 5671
#   to_port                  = 5671
#   protocol                 = "tcp"
#   source_security_group_id = aws_security_group.cloud_design_rabbitmq_sg.id
#   security_group_id        = aws_security_group.eks_node_sg.id
#   description              = "Allow EKS nodes to access RabbitMQ AMQPS"
# }