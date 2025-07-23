#!/bin/bash
# scripts/deploy.sh

set -e

# Configuration
REGION="us-west-2"
CLUSTER_NAME="microservices-cluster"
NAMESPACE="microservices"

# Couleurs pour l'affichage
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

echo_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

echo_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Vérifier les prérequis
check_prerequisites() {
    echo_info "Vérification des prérequis..."
    
    # Vérifier AWS CLI
    if ! command -v aws &> /dev/null; then
        echo_error "AWS CLI n'est pas installé"
        exit 1
    fi
    
    # Vérifier kubectl
    if ! command -v kubectl &> /dev/null; then
        echo_error "kubectl n'est pas installé"
        exit 1
    fi
    
    # Vérifier Terraform
    if ! command -v terraform &> /dev/null; then
        echo_error "Terraform n'est pas installé"
        exit 1
    fi
    
    # Vérifier Docker
    if ! command -v docker &> /dev/null; then
        echo_error "Docker n'est pas installé"
        exit 1
    fi
    
    echo_info "Tous les prérequis sont installés"
}

# Déployer l'infrastructure avec Terraform
deploy_infrastructure() {
    echo_info "Déploiement de l'infrastructure avec Terraform..."
    
    cd terraform
    
    # Initialiser Terraform
    terraform init
    
    # Planifier le déploiement
    terraform plan -out=tfplan
    
    # Appliquer les changements
    terraform apply tfplan
    
    echo_info "Infrastructure déployée avec succès"
    cd ..
}

# Configurer kubectl pour EKS
configure_kubectl() {
    echo_info "Configuration de kubectl pour EKS..."
    
    aws eks update-kubeconfig --region $REGION --name $CLUSTER_NAME
    
    echo_info "kubectl configuré avec succès"
}

# Construire et pousser les images Docker
build_and_push_images() {
    echo_info "Construction et publication des images Docker..."
    
    # Récupérer les URLs des repositories ECR
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
    
    # Se connecter à ECR
    aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $ECR_REGISTRY
    
    # Construire et pousser inventory-app
    echo_info "Construction de inventory-app..."
    docker build -t inventory-app ./inventory-app
    docker tag inventory-app:latest $ECR_REGISTRY/inventory-app:latest
    docker push $ECR_REGISTRY/inventory-app:latest
    
    # Construire et pousser billing-app
    echo_info "Construction de billing-app..."
    docker build -t billing-app ./billing-app
    docker tag billing-app:latest $ECR_REGISTRY/billing-app:latest
    docker push $ECR_REGISTRY/billing-app:latest
    
    # Construire et pousser api-gateway-app
    echo_info "Construction de api-gateway-app..."
    docker build -t api-gateway-app ./api-gateway-app
    docker tag api-gateway-app:latest $ECR_REGISTRY/api-gateway-app:latest
    docker push $ECR_REGISTRY/api-gateway-app:latest
    
    echo_info "Images Docker publiées avec succès"
}

# Mettre à jour les secrets Kubernetes
update_secrets() {
    echo_info "Mise à jour des secrets Kubernetes..."
    
    # Récupérer les informations des bases de données
    INVENTORY_DB_ENDPOINT=$(terraform -chdir=terraform output -raw rds_endpoints | jq -r '.inventory')
    BILLING_DB_ENDPOINT=$(terraform -chdir=terraform output -raw rds_endpoints | jq -r '.billing')
    
    # Récupérer les mots de passe des bases de données
    INVENTORY_DB_PASSWORD=$(aws secretsmanager get-secret-value --secret-id microservices-cluster-inventory-db-password --query SecretString --output text | jq -r '.password')
    BILLING_DB_PASSWORD=$(aws secretsmanager get-secret-value --secret-id microservices-cluster-billing-db-password --query SecretString --output text | jq -r '.password')
    
    # Récupérer les informations RabbitMQ
    RABBITMQ_ENDPOINT=$(terraform -chdir=terraform output -raw rabbitmq_endpoint)
    
    # Créer les secrets
    kubectl create secret generic database-secrets \
        --from-literal=inventory-db-url="postgres://postgres:$INVENTORY_DB_PASSWORD@$INVENTORY_DB_ENDPOINT:5432/inventory" \
        --from-literal=billing-db-url="postgres://postgres:$BILLING_DB_PASSWORD@$BILLING_DB_ENDPOINT:5432/billing" \
        --from-literal=inventory-db-user="postgres" \
        --from-literal=billing-db-user="postgres" \
        --from-literal=inventory-db-password="$INVENTORY_DB_PASSWORD" \
        --from-literal=billing-db-password="$BILLING_DB_PASSWORD" \
        --namespace=$NAMESPACE \
        --dry-run=client -o yaml | kubectl apply -f -
    
    kubectl create secret generic rabbitmq-secrets \
        --from-literal=rabbitmq-url="$RABBITMQ_ENDPOINT" \
        --from-literal=rabbitmq-user="admin" \
        --from-literal=rabbitmq-password="$(terraform -chdir=terraform output -raw rabbitmq_password)" \
        --namespace=$NAMESPACE \
        --dry-run=client -o yaml | kubectl apply -f -
    
    echo_info "Secrets mis à jour avec succès"
}

# Mettre à jour les manifestes Kubernetes
update_manifests() {
    echo_info "Mise à jour des manifestes Kubernetes..."
    
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
    
    # Remplacer les URLs des images ECR
    sed -i "s|YOUR_ECR_REPOSITORY_URL|$ECR_REGISTRY|g" kubernetes/*.yaml
    
    # Mettre à jour les ARNs Cognito et certificats
    USER_POOL_ID=$(terraform -chdir=terraform output -raw cognito_user_pool_id)
    CLIENT_ID=$(terraform -chdir=terraform output -raw cognito_user_pool_client_id)
    
    # Ces valeurs doivent être mises à jour manuellement
    echo_warn "Veuillez mettre à jour manuellement les annotations suivantes dans kubernetes/ingress.yaml:"
    echo_warn "- alb.ingress.kubernetes.io/certificate-arn"
    echo_warn "- alb.ingress.kubernetes.io/auth-idp-cognito UserPoolArn"
    echo_warn "- alb.ingress.kubernetes.io/auth-idp-cognito UserPoolClientId"
    echo_warn "- alb.ingress.kubernetes.io/auth-idp-cognito UserPoolDomain"
    echo_warn "- spec.rules[].host"
    
    echo_info "Manifestes mis à jour"
}

# Déployer les applications Kubernetes
deploy_applications() {
    echo_info "Déploiement des applications Kubernetes..."
    
    # Appliquer les manifestes
    kubectl apply -f kubernetes/
    
    # Attendre que les pods soient prêts
    echo_info "Attente que les pods soient prêts..."
    kubectl wait --for=condition=Ready pods --all -n $NAMESPACE --timeout=300s
    
    echo_info "Applications déployées avec succès"
}

# Vérifier le déploiement
verify_deployment() {
    echo_info "Vérification du déploiement..."
    
    # Vérifier les pods
    kubectl get pods -n $NAMESPACE
    
    # Vérifier les services
    kubectl get services -n $NAMESPACE
    
    # Vérifier l'ingress
    kubectl get ingress -n $NAMESPACE
    
    # Obtenir l'URL du load balancer
    LOAD_BALANCER_URL=$(kubectl get ingress microservices-ingress -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
    
    if [ -n "$LOAD_BALANCER_URL" ]; then
        echo_info "Application accessible à l'adresse : https://$LOAD_BALANCER_URL"
    else
        echo_warn "L'adresse du load balancer n'est pas encore disponible"
    fi
}

# Fonction principale
main() {
    echo_info "Début du déploiement..."
    
    check_prerequisites
    deploy_infrastructure
    configure_kubectl
    build_and_push_images
    update_secrets
    update_manifests
    deploy_applications
    verify_deployment
    
    echo_info "Déploiement terminé avec succès !"
}

# Exécuter le script principal
main "$@"