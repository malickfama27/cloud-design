#!/bin/bash
NAMESPACE=cloud

echo "=== Nettoyage du namespace $NAMESPACE ==="

# 1. Supprimer toutes les ressources
echo "Suppression des ressources..."
kubectl delete all --all -n $NAMESPACE --force --grace-period=0 --ignore-not-found=true
kubectl delete pvc,secrets,configmaps,ingress,services,endpoints,events --all -n $NAMESPACE --force --grace-period=0 --ignore-not-found=true

# 2. Patch avec finalizers vides
echo "Patch des finalizers..."
kubectl patch namespace $NAMESPACE -p '{"spec":{"finalizers":[]}}' --type=merge

# 3. Si ça ne marche pas, utiliser l'API directe
echo "Force via API..."
kubectl proxy &
PROXY_PID=$!
sleep 2

curl -k -H "Content-Type: application/json" \
  -X PUT --data '{"spec":{"finalizers":[]}}' \
  http://127.0.0.1:8001/api/v1/namespaces/$NAMESPACE/finalize

kill $PROXY_PID

# 4. Vérifier
echo "Vérification..."
kubectl get namespace $NAMESPACE 2>/dev/null || echo "Namespace $NAMESPACE supprimé avec succès!"