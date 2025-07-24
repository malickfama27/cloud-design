#!/bin/bash
# exec > sortie_debug.txt 2>&1
# exec > sortie_debug.txt 2>&1
# bash debug.sh > sortie_debug.txt 2>&1

echo "=== Étapes de débogage pour le problème de connectivité RDS ==="

echo "1. Vérifier l'état de la base de données RDS"
aws rds describe-db-instances --db-instance-identifier my-eks-cluster-inventory-db --region us-west-2

echo "2. Vérifier les subnets de la base de données"
aws ec2 describe-subnets --filters "Name=tag:Name,Values=my-eks-cluster-database-subnet*" --region us-west-2

echo "3. Vérifier les routes des subnets database"
aws ec2 describe-route-tables --filters "Name=tag:Name,Values=my-eks-cluster-database-route-table*" --region us-west-2

echo "4. Vérifier la connectivité depuis un pod de test"
kubectl run debug-pod --image=busybox:1.35 --rm -it --restart=Never -n cloud -- /bin/sh

echo "Dans le pod de debug, tester :"
echo "nc -zv my-eks-cluster-inventory-db.c98aaiu4ilky.us-west-2.rds.amazonaws.com 5432"

echo "5. Vérifier les security groups"
echo "RDS Security Group:"
aws ec2 describe-security-groups --filters "Name=group-name,Values=my-eks-cluster-rds-sg" --region us-west-2

echo "EKS Node Security Group:"
aws ec2 describe-security-groups --filters "Name=group-name,Values=my-eks-cluster-eks-node-sg" --region us-west-2

echo "6. Vérifier les logs détaillés pour inventory"
kubectl logs deployment/inventory-app-deployment -n cloud 

echo "7. Vérifier les événements du deployment pour inventory"
kubectl describe deployment inventory-app-deployment -n cloud

# echo "8. Vérifier les logs détaillés pour billing"
# kubectl logs deployment/billing-app -n cloud 

# echo "9. Vérifier les événements du deployment pour billing"
# kubectl describe deployment billing-app -n cloud

echo "10. Vérifier les logs détaillés pour l'API Gateway"
kubectl logs deployment/api-gateway-deployment -n cloud 

echo "10. Vérifier les événements du deployment pour l'API Gateway"
kubectl describe deployment api-gateway-deployment -n cloud


