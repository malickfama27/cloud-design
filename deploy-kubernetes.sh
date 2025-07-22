#!/bin/bash

# Variables
NAMESPACE="cloud"
MANIFESTS_DIR="./kubernetes"

echo "🚀 Déploiement des manifests Kubernetes dans le cluster EKS..."

# 1. Vérifie que le cluster est accessible
if ! kubectl get nodes > /dev/null 2>&1; then
  echo "❌ Erreur : kubectl est bien installé mais ne peut pas atteindre le cluster."
  exit 1
else
  echo "✅ kubectl est connecté au cluster EKS."
fi


# 2. Créer le namespace s'il n'existe pas
if ! kubectl get namespace "$NAMESPACE" > /dev/null 2>&1; then
  echo "📦 Création du namespace '$NAMESPACE'..."
  kubectl create namespace "$NAMESPACE"
else
  echo "✅ Namespace '$NAMESPACE' déjà existant."
fi

# 3. Appliquer les manifests par répertoire
apply_dir() {
  DIR="$1"
  if [ -d "$DIR" ]; then
    echo "📁 Application des manifests dans $DIR..."
    kubectl apply -f "$DIR"
  else
    echo "⚠️ Répertoire $DIR introuvable (ignoré)."
  fi
}

# 4. Application séquentielle des sous-dossiers (adapter si besoin)
apply_dir "$MANIFESTS_DIR/namespaces"
apply_dir "$MANIFESTS_DIR/secrets"
apply_dir "$MANIFESTS_DIR/configmaps"
apply_dir "$MANIFESTS_DIR/services"
apply_dir "$MANIFESTS_DIR/deployments"
apply_dir "$MANIFESTS_DIR/hpa"
apply_dir "$MANIFESTS_DIR/ingress"


# 5. Afficher les ressources dans le namespace
echo "📊 État des ressources dans le namespace '$NAMESPACE' :"
kubectl get all -n "$NAMESPACE"

# 6. Obtenir l'URL du ALB Ingress (si applicable)
echo "🌐 Adresse publique de l'application (si Ingress est actif) :"
kubectl get ingress -n "$NAMESPACE" -o jsonpath='{.items[*].status.loadBalancer.ingress[*].hostname}'
echo -e "\n✅ Déploiement terminé avec succès !"
