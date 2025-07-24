#!/bin/bash

# Script de nettoyage des ressources AWS avant terraform destroy
# Usage: ./cleanup-aws-resources.sh [vpc-id] [region]

set -e

# Configuration
VPC_ID=${1:-"vpc-00a29486aeb4fd6f9"}
REGION=${2:-"us-west-2"}
NAMESPACE="cloud"
CLUSTER_NAME="my-eks-cluster"  # Remplacez par votre nom de cluster

# Couleurs pour les messages
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Fonction pour afficher les messages
log() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Fonction pour vérifier si une commande existe
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Vérification des prérequis
log "Vérification des prérequis..."
if ! command_exists aws; then
    error "AWS CLI n'est pas installé"
    exit 1
fi

if ! command_exists kubectl; then
    warning "kubectl n'est pas installé - certaines opérations seront ignorées"
fi

# Configuration AWS
log "Configuration AWS pour la région: $REGION"
export AWS_DEFAULT_REGION=$REGION

echo -e "${BLUE}=== NETTOYAGE DES RESSOURCES AWS ===${NC}"
echo "VPC ID: $VPC_ID"
echo "Région: $REGION"
echo "Namespace K8s: $NAMESPACE"
echo ""

# 1. Suppression des ressources Kubernetes
if command_exists kubectl; then
    log "1. Suppression des ressources Kubernetes..."
    
    # Vérifier si le cluster est accessible
    if kubectl cluster-info &>/dev/null; then
        log "  - Suppression de l'Ingress..."
        kubectl delete ingress -n $NAMESPACE --all --ignore-not-found=true --timeout=60s
        
        log "  - Suppression des services LoadBalancer..."
        kubectl delete svc -n $NAMESPACE --all --ignore-not-found=true --timeout=60s
        
        log "  - Suppression de tous les pods..."
        kubectl delete pods -n $NAMESPACE --all --ignore-not-found=true --timeout=60s
        
        log "  - Suppression de toutes les ressources du namespace..."
        kubectl delete all --all -n $NAMESPACE --ignore-not-found=true --timeout=120s
        
        log "  - Attente de la suppression des ressources..."
        sleep 30
    else
        warning "  - Cluster Kubernetes non accessible, passage à l'étape suivante"
    fi
else
    warning "1. kubectl non disponible, passage à l'étape suivante"
fi

# 2. Suppression des Load Balancers
log "2. Suppression des Application Load Balancers..."
ALB_ARNS=$(aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerArn" --output text 2>/dev/null || echo "")
if [ -n "$ALB_ARNS" ]; then
    for ALB_ARN in $ALB_ARNS; do
        log "  - Suppression ALB: $ALB_ARN"
        aws elbv2 delete-load-balancer --load-balancer-arn "$ALB_ARN" 2>/dev/null || warning "    Échec de suppression ALB: $ALB_ARN"
    done
    log "  - Attente de la suppression des ALB..."
    sleep 60
else
    log "  - Aucun ALB trouvé dans le VPC"
fi

# 3. Suppression des Target Groups
log "3. Suppression des Target Groups..."
TG_ARNS=$(aws elbv2 describe-target-groups --query "TargetGroups[?VpcId=='$VPC_ID'].TargetGroupArn" --output text 2>/dev/null || echo "")
if [ -n "$TG_ARNS" ]; then
    for TG_ARN in $TG_ARNS; do
        log "  - Suppression Target Group: $TG_ARN"
        aws elbv2 delete-target-group --target-group-arn "$TG_ARN" 2>/dev/null || warning "    Échec de suppression TG: $TG_ARN"
    done
else
    log "  - Aucun Target Group trouvé dans le VPC"
fi

# 4. Suppression des Security Groups (sauf default)
log "4. Suppression des Security Groups..."
SG_IDS=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text 2>/dev/null || echo "")
if [ -n "$SG_IDS" ]; then
    for SG_ID in $SG_IDS; do
        log "  - Suppression Security Group: $SG_ID"
        aws ec2 delete-security-group --group-id "$SG_ID" 2>/dev/null || warning "    Échec de suppression SG: $SG_ID (peut avoir des dépendances)"
    done
else
    log "  - Aucun Security Group personnalisé trouvé"
fi

# 5. Suppression des Network Interfaces
log "5. Suppression des Network Interfaces..."
SUBNET_IDS=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query "Subnets[].SubnetId" --output text 2>/dev/null || echo "")
if [ -n "$SUBNET_IDS" ]; then
    for SUBNET_ID in $SUBNET_IDS; do
        log "  - Vérification des interfaces réseau dans le subnet: $SUBNET_ID"
        ENI_IDS=$(aws ec2 describe-network-interfaces --filters "Name=subnet-id,Values=$SUBNET_ID" --query "NetworkInterfaces[].NetworkInterfaceId" --output text 2>/dev/null || echo "")
        if [ -n "$ENI_IDS" ]; then
            for ENI_ID in $ENI_IDS; do
                log "    - Suppression Network Interface: $ENI_ID"
                aws ec2 delete-network-interface --network-interface-id "$ENI_ID" 2>/dev/null || warning "      Échec de suppression ENI: $ENI_ID"
            done
        fi
    done
else
    log "  - Aucun subnet trouvé dans le VPC"
fi

# 6. Suppression des adresses IP élastiques
log "6. Suppression des adresses IP élastiques..."
EIP_ALLOCS=$(aws ec2 describe-addresses --query "Addresses[?Domain=='vpc'].AllocationId" --output text 2>/dev/null || echo "")
if [ -n "$EIP_ALLOCS" ]; then
    for EIP_ALLOC in $EIP_ALLOCS; do
        log "  - Libération adresse IP élastique: $EIP_ALLOC"
        aws ec2 release-address --allocation-id "$EIP_ALLOC" 2>/dev/null || warning "    Échec de libération EIP: $EIP_ALLOC"
    done
else
    log "  - Aucune adresse IP élastique trouvée"
fi

# 7. Suppression des NAT Gateways
log "7. Suppression des NAT Gateways..."
if [ -n "$SUBNET_IDS" ]; then
    for SUBNET_ID in $SUBNET_IDS; do
        NAT_GW_IDS=$(aws ec2 describe-nat-gateways --filter "Name=subnet-id,Values=$SUBNET_ID" --query "NatGateways[?State!='deleted'].NatGatewayId" --output text 2>/dev/null || echo "")
        if [ -n "$NAT_GW_IDS" ]; then
            for NAT_GW_ID in $NAT_GW_IDS; do
                log "  - Suppression NAT Gateway: $NAT_GW_ID"
                aws ec2 delete-nat-gateway --nat-gateway-id "$NAT_GW_ID" 2>/dev/null || warning "    Échec de suppression NAT Gateway: $NAT_GW_ID"
            done
        fi
    done
else
    log "  - Aucun NAT Gateway trouvé"
fi

# 8. Suppression des Internet Gateways
log "8. Détachement des Internet Gateways..."
IGW_IDS=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC_ID" --query "InternetGateways[].InternetGatewayId" --output text 2>/dev/null || echo "")
if [ -n "$IGW_IDS" ]; then
    for IGW_ID in $IGW_IDS; do
        log "  - Détachement Internet Gateway: $IGW_ID"
        aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID" 2>/dev/null || warning "    Échec de détachement IGW: $IGW_ID"
    done
else
    log "  - Aucun Internet Gateway attaché trouvé"
fi

# 9. Suppression des instances EC2
log "9. Suppression des instances EC2..."
INSTANCE_IDS=$(aws ec2 describe-instances --filters "Name=vpc-id,Values=$VPC_ID" "Name=instance-state-name,Values=running,stopped,stopping" --query "Reservations[].Instances[].InstanceId" --output text 2>/dev/null || echo "")
if [ -n "$INSTANCE_IDS" ]; then
    for INSTANCE_ID in $INSTANCE_IDS; do
        log "  - Arrêt de l'instance: $INSTANCE_ID"
        aws ec2 terminate-instances --instance-ids "$INSTANCE_ID" 2>/dev/null || warning "    Échec d'arrêt de l'instance: $INSTANCE_ID"
    done
else
    log "  - Aucune instance EC2 trouvée"
fi

# 10. Attente finale
log "10. Attente finale pour la propagation des suppressions..."
sleep 60

# Vérification finale
log "Vérification finale des ressources restantes..."
REMAINING_ALBS=$(aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerArn" --output text 2>/dev/null || echo "")
REMAINING_ENIS=$(aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC_ID" --query "NetworkInterfaces[].NetworkInterfaceId" --output text 2>/dev/null || echo "")

if [ -n "$REMAINING_ALBS" ]; then
    warning "Des ALB sont encore présents: $REMAINING_ALBS"
fi

if [ -n "$REMAINING_ENIS" ]; then
    warning "Des interfaces réseau sont encore présentes: $REMAINING_ENIS"
fi

echo ""
echo -e "${GREEN}=== NETTOYAGE TERMINÉ ===${NC}"
echo "Vous pouvez maintenant exécuter 'terraform destroy' en toute sécurité."
echo ""
echo "Si des erreurs persistent, attendez quelques minutes et relancez le script."
echo "Certaines ressources peuvent prendre du temps à être complètement supprimées."