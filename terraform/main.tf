#ECR Repository 
resource "aws_ecr_repository" "ecr_repositories" {
    for_each = toset([
        "inventory-app",
        "billing-app",
        "api-gateway-app",
    ])
    name = each.value
    image_tag_mutability = "MUTABLE"

    image_scanning_configuration {
        scan_on_push = true
    }
    tags = {    
        Name = "${var.cluster_name}-${each.value}-ecr-repository"
    }
  
}