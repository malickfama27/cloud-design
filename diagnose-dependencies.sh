#!/bin/bash

# Script de diagnostic des dépendances AWS
# Usage: ./diagnose-dependencies.sh [vpc-id] [region]

set -e

# Configuration
VPC_ID=${1:-"vpc-01ae1ea5451f8fc7d"}
REGION=${2:-"us-west-2"}
SUBNET_IDS="subnet-05762d466a07fc0f8,subnet-0275a7b4993375745"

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

# Configuration AWS
export AWS_DEFAULT_REGION=$REGION

echo -e "${BLUE}=== DIAGNOSTIC DES DÉPENDANCES AWS ===${NC}"
echo "VPC ID: $VPC_ID"
echo "Région: $REGION"
echo "Subnets problématiques: $SUBNET_IDS"
echo ""

# 1. Vérification des Load Balancers
log "1. Vérification des Load Balancers..."
echo "Application Load Balancers:"
aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$VPC_ID'].{Name:LoadBalancerName,ARN:LoadBalancerArn,State:State.Code}" --output table 2>/dev/null || echo "Aucun ALB trouvé"

echo ""
echo "Classic Load Balancers:"
aws elb describe-load-balancers --query "LoadBalancerDescriptions[?VPCId=='$VPC_ID'].{Name:LoadBalancerName,VPC:VPCId}" --output table 2>/dev/null || echo "Aucun ELB classique trouvé"

# 2. Vérification des Target Groups
log "2. Vérification des Target Groups..."
aws elbv2 describe-target-groups --query "TargetGroups[?VpcId=='$VPC_ID'].{Name:TargetGroupName,ARN:TargetGroupArn,Type:TargetType}" --output table 2>/dev/null || echo "Aucun Target Group trouvé"

# 3. Vérification des instances EC2
log "3. Vérification des instances EC2..."
aws ec2 describe-instances --filters "Name=vpc-id,Values=$VPC_ID" --query "Reservations[].Instances[?State.Name!='terminated'].{InstanceId:InstanceId,State:State.Name,SubnetId:SubnetId,Type:InstanceType}" --output table 2>/dev/null || echo "Aucune instance trouvée"

# 4. Vérification des Network Interfaces
log "4. Vérification des Network Interfaces..."
IFS=',' read -ra SUBNET_ARRAY <<< "$SUBNET_IDS"
for SUBNET_ID in "${SUBNET_ARRAY[@]}"; do
    echo "Interfaces réseau dans le subnet $SUBNET_ID:"
    aws ec2 describe-network-interfaces --filters "Name=subnet-id,Values=$SUBNET_ID" --query "NetworkInterfaces[].{Id:NetworkInterfaceId,Type:InterfaceType,Status:Status,Description:Description}" --output table 2>/dev/null || echo "Aucune interface trouvée"
    echo ""
done

# 5. Vérification des Security Groups
log "5. Vérification des Security Groups..."
aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" --query "SecurityGroups[].{GroupId:GroupId,GroupName:GroupName,Description:Description}" --output table 2>/dev/null || echo "Aucun Security Group trouvé"

# 6. Vérification des NAT Gateways
log "6. Vérification des NAT Gateways..."
IFS=',' read -ra SUBNET_ARRAY <<< "$SUBNET_IDS"
for SUBNET_ID in "${SUBNET_ARRAY[@]}"; do
    echo "NAT Gateways dans le subnet $SUBNET_ID:"
    aws ec2 describe-nat-gateways --filter "Name=subnet-id,Values=$SUBNET_ID" --query "NatGateways[?State!='deleted'].{Id:NatGatewayId,State:State,SubnetId:SubnetId}" --output table 2>/dev/null || echo "Aucun NAT Gateway trouvé"
    echo ""
done

# 7. Vérification des adresses IP élastiques
log "7. Vérification des adresses IP élastiques..."
aws ec2 describe-addresses --query "Addresses[?Domain=='vpc'].{AllocationId:AllocationId,PublicIp:PublicIp,AssociationId:AssociationId,InstanceId:InstanceId}" --output table 2>/dev/null || echo "Aucune adresse IP élastique trouvée"

# 8. Vérification des Internet Gateways
log "8. Vérification des Internet Gateways..."
aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC_ID" --query "InternetGateways[].{Id:InternetGatewayId,State:Attachments[0].State}" --output table 2>/dev/null || echo "Aucun Internet Gateway trouvé"

# 9. Vérification des VPC Endpoints
log "9. Vérification des VPC Endpoints..."
aws ec2 describe-vpc-endpoints --filters "Name=vpc-id,Values=$VPC_ID" --query "VpcEndpoints[].{Id:VpcEndpointId,Service:ServiceName,State:State}" --output table 2>/dev/null || echo "Aucun VPC Endpoint trouvé"

# 10. Vérification des ressources EKS
log "10. Vérification des ressources EKS..."
echo "Clusters EKS:"
aws eks list-clusters --query "clusters" --output table 2>/dev/null || echo "Aucun cluster EKS trouvé"

# 11. Vérification des ressources RDS
log "11. Vérification des ressources RDS..."
echo "Instances RDS:"
aws rds describe-db-instances --query "DBInstances[?DBSubnetGroup.VpcId=='$VPC_ID'].{Id:DBInstanceIdentifier,Status:DBInstanceStatus,Engine:Engine}" --output table 2>/dev/null || echo "Aucune instance RDS trouvée"

echo "Subnet Groups RDS:"
aws rds describe-db-subnet-groups --query "DBSubnetGroups[?VpcId=='$VPC_ID'].{Name:DBSubnetGroupName,VpcId:VpcId}" --output table 2>/dev/null || echo "Aucun subnet group RDS trouvé"

# 12. Vérification des ressources Lambda
log "12. Vérification des ressources Lambda..."
echo "Fonctions Lambda avec VPC:"
aws lambda list-functions --query "Functions[?VpcConfig.VpcId=='$VPC_ID'].{Name:FunctionName,VpcId:VpcConfig.VpcId}" --output table 2>/dev/null || echo "Aucune fonction Lambda avec VPC trouvée"

# 13. Vérification des routes
log "13. Vérification des tables de routage..."
aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_ID" --query "RouteTables[].{Id:RouteTableId,Routes:Routes[].{Destination:DestinationCidrBlock,Gateway:GatewayId,Instance:InstanceId,Interface:NetworkInterfaceId}}" --output table 2>/dev/null || echo "Aucune table de routage trouvée"

echo ""
echo -e "${GREEN}=== DIAGNOSTIC TERMINÉ ===${NC}"
echo "Utilisez ces informations pour identifier les dépendances à supprimer manuellement."
echo "Lancez ensuite le script cleanup-aws-resources.sh pour nettoyer automatiquement."