
#ECR Repository 
resource "aws_ecr_repository" "ecr_repositories" {
    for_each = toset([
        "inventory-app",
        "billing-app",
        "api-gateway",
    ])
    name = each.value
    image_tag_mutability = "MUTABLE"

    image_scanning_configuration {
        scan_on_push = true
    }
     force_delete = true # facultatif si tu veux le recréer automatiquement

    lifecycle {
        prevent_destroy = false
        create_before_destroy = true
        ignore_changes = [image_tag_mutability] # optionnel
    }
    
    tags = {    
        Name = "${var.cluster_name}-${each.value}-ecr-repository"
    }
  
}

#IAM Role for AWS Load Balancer Controller
# IAM Role : C'est un rôle IAM qui permet au contrôleur AWS Load Balancer de s'authentifier et d'interagir avec d'autres services AWS. Il définit les permissions nécessaires pour gérer les Load Balancers.
resource "aws_iam_role" "aws_load_balancer_controller_role" {
    name = "${var.cluster_name}-aws-load-balancer-controller-role"
    assume_role_policy = jsonencode({
        Version = "2012-10-17",
        Statement = [
            {
                Effect = "Allow",
                Principal = {
                    Federated = aws_iam_openid_connect_provider.eks.arn
                }
                Action = "sts:AssumeRoleWithWebIdentity"
                Condition = {
                    StringEquals = {
                        "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller"
                        "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:aud" = "sts.amazonaws.com"
                    }
                }

            }
        ]
    })
}



#Service Account for AWS Load Balancer Controller
# Service Account : C'est comme un compte utilisateur pour le contrôleur AWS Load Balancer. Il lui permet d'interagir avec d'autres services AWS en utilisant les permissions définies dans le rôle IAM associé.
resource "kubernetes_service_account" "aws_load_balancer_controller" {
    metadata {
        name      = "aws-load-balancer-controller"
        namespace = "kube-system"
        annotations = {
            "eks.amazonaws.com/role-arn" = aws_iam_role.aws_load_balancer_controller_role.arn
        }
    }
}


#AWS Load Balancer Controller
#AWS Load Balancer Controller : C'est un contrôleur qui gère les Load Balancers (équilibreurs de charge) pour les applications déployées dans ton cluster EKS. Il s'assure que les requêtes sont correctement distribuées entre les instances de ton application.
resource "helm_release" "aws_load_balancer_controller" {
  name       = "aws-load-balancer-controller"
#   repository = "https://aws.github.io/eks-charts"
  chart      = "./chart/aws-load-balancer-controller-1.8.0.tgz"
#   version    = "1.8.0"  # Updated to newer version
  namespace  = "kube-system"  # Changed to kube-system as per AWS docs
  
  set =[
     {
    name  = "clusterName"
    value = aws_eks_cluster.eks_kluster_main.name
    },
  
   {
    name  = "serviceAccount.create"
    value = "false"
    },
  
   {
    name  = "serviceAccount.name"
    value = "aws-load-balancer-controller"
    }
  ]
  depends_on = [
    aws_eks_node_group.eks_node_group,
    kubernetes_service_account.aws_load_balancer_controller,
    aws_iam_role_policy_attachment.aws_load_balancer_controller_policy_attachment
  ]
}
# OIDC Provider for EKS
# OIDC Provider : C'est un fournisseur d'identité qui permet à EKS de gérer les identités et les permissions pour les services et les applications déployées dans le cluster. Il est utilisé pour authentifier les rôles IAM avec les services Kubernetes.
data "tls_certificate" "eks_oidc_certificate" {
    url = aws_eks_cluster.eks_kluster_main.identity[0].oidc[0].issuer
  
}
#openID Connect Provider for EKS
# OpenID Connect Provider : C'est un fournisseur d'identité qui permet à EKS de utiliser des identités externes pour s'authentifier et autoriser l'accès aux ressources AWS. Il est utilisé pour permettre aux services Kubernetes de s'authentifier auprès d'AWS en utilisant des jetons OIDC.
resource "aws_iam_openid_connect_provider" "eks" {
    url = aws_eks_cluster.eks_kluster_main.identity[0].oidc[0].issuer
    client_id_list = ["sts.amazonaws.com"]
    thumbprint_list = [data.tls_certificate.eks_oidc_certificate.certificates[0].sha1_fingerprint]
}

#IAM Policy for AWS Load Balancer Controller
# IAM Policy : C'est une politique IAM qui définit les permissions nécessaires pour le contrôleur AWS Load Balancer. Elle permet au contrôleur de gérer les Load Balancers et d'interagir avec d'autres services AWS.
resource "aws_iam_policy" "aws_load_balancer_controller_policy" {
    name        = "${var.cluster_name}-aws-load-balancer-controller-policy"
    description = "Policy for AWS Load Balancer Controller"
    policy      = jsonencode({
        Version = "2012-10-17",
        Statement = [
            {
                Effect = "Allow"
               Action = [
                    "iam:CreateServiceLinkedRole",
                    "ec2:DescribeAccountAttributes",
                    "ec2:DescribeAddresses",
                    "ec2:DescribeAvailabilityZones",
                    "ec2:DescribeInternetGateways",
                    "ec2:DescribeVpcs",
                    "ec2:DescribeSubnets",
                    "ec2:DescribeSecurityGroups",
                    "ec2:DescribeInstances",
                    "ec2:DescribeNetworkInterfaces",
                    "ec2:DescribeTags",
                    "ec2:GetCoipPoolUsage",
                    "ec2:DescribeCoipPools",
                    "elasticloadbalancing:DescribeLoadBalancers",
                    "elasticloadbalancing:DescribeLoadBalancerAttributes",
                    "elasticloadbalancing:DescribeListeners",
                    "elasticloadbalancing:DescribeListenerCertificates",
                    "elasticloadbalancing:DescribeSSLPolicies",
                    "elasticloadbalancing:DescribeRules",
                    "elasticloadbalancing:DescribeTargetGroups",
                    "elasticloadbalancing:DescribeTargetGroupAttributes",
                    "elasticloadbalancing:DescribeTargetHealth",
                    "elasticloadbalancing:DescribeTags"
                ]
                Resource = "*"
            },
            {
                Effect = "Allow"
                Action = [
                    "cognito-idp:DescribeUserPoolClient",
                    "acm:ListCertificates",
                    "acm:DescribeCertificate",
                    "iam:ListServerCertificates",
                    "iam:GetServerCertificate",
                    "waf-regional:GetWebACL",
                    "waf-regional:GetWebACLForResource",
                    "waf-regional:AssociateWebACL",
                    "waf-regional:DisassociateWebACL",
                    "wafv2:GetWebACL",
                    "wafv2:GetWebACLForResource",
                    "wafv2:AssociateWebACL",
                    "wafv2:DisassociateWebACL",
                    "shield:DescribeProtection",
                    "shield:GetSubscriptionState",
                    "shield:DescribeSubscription",
                    "shield:CreateProtection",
                    "shield:DeleteProtection"
            ]
                Resource = "*"

            },
            {
                Effect = "Allow"
                Action = [
                    "ec2:AuthorizeSecurityGroupIngress",
                    "ec2:RevokeSecurityGroupIngress"
                ]
                Resource = "*"
            },
            {
                Effect = "Allow"
                Action = [
                    "ec2:CreateSecurityGroup"
                ]
                Resource = "*"
            },
            {
                Effect = "Allow"
                Action = [
                 "ec2:CreateTags"
                ]
                Resource = "arn:aws:ec2:*:*:security-group/*"
                Condition = {
                StringEquals = {
                    "ec2:CreateAction" = "CreateSecurityGroup"
                }
                Null = {
                    "aws:RequestedRegion" = "false"
                }
                }
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:CreateLoadBalancer",
                    "elasticloadbalancing:CreateTargetGroup"
                ]
                Resource = "*"
                Condition = {
                Null = {
                    "aws:RequestedRegion" = "false"
                }
                }
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:CreateListener",
                    "elasticloadbalancing:DeleteListener",
                    "elasticloadbalancing:CreateRule",
                    "elasticloadbalancing:DeleteRule"
                ]
                Resource = "*"
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:AddTags",
                    "elasticloadbalancing:RemoveTags"
                ]
                Resource = [
                    "arn:aws:elasticloadbalancing:*:*:targetgroup/*/*",
                    "arn:aws:elasticloadbalancing:*:*:loadbalancer/net/*/*",
                    "arn:aws:elasticloadbalancing:*:*:loadbalancer/app/*/*"
                ]
                Condition = {
                Null = {
                    "aws:RequestedRegion" = "false"
                    "aws:ResourceTag/elbv2.k8s.aws/cluster" = "false"
                }
                }
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:AddTags",
                    "elasticloadbalancing:RemoveTags"
                ]
                Resource = [
                    "arn:aws:elasticloadbalancing:*:*:listener/net/*/*/*",
                    "arn:aws:elasticloadbalancing:*:*:listener/app/*/*/*",
                    "arn:aws:elasticloadbalancing:*:*:listener-rule/net/*/*/*",
                    "arn:aws:elasticloadbalancing:*:*:listener-rule/app/*/*/*"
                    ]
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:ModifyLoadBalancerAttributes",
                    "elasticloadbalancing:SetIpAddressType",
                    "elasticloadbalancing:SetSecurityGroups",
                    "elasticloadbalancing:SetSubnets",
                    "elasticloadbalancing:DeleteLoadBalancer",
                    "elasticloadbalancing:ModifyTargetGroup",
                    "elasticloadbalancing:ModifyTargetGroupAttributes",
                    "elasticloadbalancing:DeleteTargetGroup"
                ]
                Resource = "*"
                Condition = {
                Null = {
                    "aws:ResourceTag/elbv2.k8s.aws/cluster" = "false"
                }
                }
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:RegisterTargets",
                    "elasticloadbalancing:DeregisterTargets"
                ]
                Resource = "arn:aws:elasticloadbalancing:*:*:targetgroup/*/*"
            },
            {
                Effect = "Allow"
                Action = [
                    "elasticloadbalancing:SetWebAcl",
                    "elasticloadbalancing:ModifyListener",
                    "elasticloadbalancing:AddListenerCertificates",
                    "elasticloadbalancing:RemoveListenerCertificates",
                    "elasticloadbalancing:ModifyRule"
                ]
                Resource = "*"
            }
        ]
    })   
  
}

#IAM Role Policy Attachment for AWS Load Balancer Controller
# IAM Role Policy Attachment : C'est une attache de politique IAM qui associe le rôle
resource "aws_iam_role_policy_attachment" "aws_load_balancer_controller_policy_attachment" {
    role       = aws_iam_role.aws_load_balancer_controller_role.name
    policy_arn = aws_iam_policy.aws_load_balancer_controller_policy.arn
  
}