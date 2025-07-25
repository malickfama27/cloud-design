#!/bin/bash

# Script de déploiement complet : Terraform -> ECR -> Kubernetes
# Usage: ./full-deployment.sh

set -e

# Configuration
TERRAFORM_DIR="./terraform"
KUBERNETES_DIR="./kubernetes"
MANIFESTS_DIRS=("deployments" "secrets" "configmaps")
REGION="us-west-2"
NAMESPACE="cloud"

# Couleurs pour les messages
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Fonction pour afficher les messages
log() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

step() {
    echo -e "${CYAN}[STEP]${NC} $1"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

# Fonction pour vérifier si une commande existe
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Vérification des prérequis
check_prerequisites() {
    log "Vérification des prérequis..."
    
    local missing_tools=()
    
    if ! command_exists terraform; then
        missing_tools+=("terraform")
    fi
    
    if ! command_exists aws; then
        missing_tools+=("aws")
    fi
    
    if ! command_exists docker; then
        missing_tools+=("docker")
    fi
    
    if ! command_exists kubectl; then
        missing_tools+=("kubectl")
    fi
    
    if ! command_exists jq; then
        missing_tools+=("jq")
    fi
    
    if [ ${#missing_tools[@]} -ne 0 ]; then
        error "Outils manquants: ${missing_tools[*]}"
        exit 1
    fi
    
    success "Tous les prérequis sont installés"
}

# Fonction pour encoder en base64
encode_base64() {
    echo -n "$1" | base64 -w 0
}

# Fonction pour configurer kubectl pour EKS
configure_kubectl() {
    local cluster_name=$1
    local max_attempts=10
    local attempt=1
    
    log "Configuration de kubectl pour le cluster EKS: $cluster_name"
    
    # Attendre que le cluster soit disponible
    log "Vérification de l'état du cluster EKS..."
    while [ $attempt -le $max_attempts ]; do
        log "Tentative $attempt/$max_attempts - Vérification du cluster..."
        
        # Vérifier si le cluster existe et est actif
        local cluster_status=$(aws eks describe-cluster --name "$cluster_name" --region "$REGION" --query 'cluster.status' --output text 2>/dev/null || echo "NOT_FOUND")
        
        if [ "$cluster_status" = "ACTIVE" ]; then
            log "Cluster EKS trouvé et actif"
            break
        elif [ "$cluster_status" = "CREATING" ]; then
            log "Cluster en cours de création... Attente de 60 secondes"
            sleep 60
        elif [ "$cluster_status" = "NOT_FOUND" ]; then
            log "Cluster non trouvé... Attente de 30 secondes"
            sleep 30
        else
            log "État du cluster: $cluster_status - Attente de 30 secondes"
            sleep 30
        fi
        
        attempt=$((attempt + 1))
    done
    
    if [ $attempt -gt $max_attempts ]; then
        error "Timeout: Le cluster EKS n'est pas disponible après $((max_attempts * 30)) secondes"
        error "Vérifiez l'état du cluster avec: aws eks describe-cluster --name $cluster_name --region $REGION"
        exit 1
    fi
    
    # Mettre à jour la configuration kubeconfig
    log "Mise à jour de la configuration kubectl..."
    if aws eks update-kubeconfig --region "$REGION" --name "$cluster_name"; then
        success "Configuration kubectl mise à jour avec succès"
    else
        error "Échec de la configuration kubectl"
        exit 1
    fi
    
    # Attendre que les nodes soient prêts
    log "Attente que les worker nodes soient prêts..."
    attempt=1
    max_attempts=20
    
    while [ $attempt -le $max_attempts ]; do
        log "Tentative $attempt/$max_attempts - Vérification des nodes..."
        
        if kubectl get nodes > /dev/null 2>&1; then
            local ready_nodes=$(kubectl get nodes --no-headers 2>/dev/null | grep -c "Ready" || echo "0")
            if [ "$ready_nodes" -gt 0 ]; then
                success "Connectivité au cluster EKS confirmée"
                log "Nodes disponibles:"
                kubectl get nodes
                return 0
            else
                log "Aucun node prêt trouvé... Attente de 30 secondes"
            fi
        else
            log "Impossible de se connecter... Attente de 30 secondes"
        fi
        
        sleep 30
        attempt=$((attempt + 1))
    done
    
    error "Timeout: Impossible de se connecter au cluster EKS après $((max_attempts * 30)) secondes"
    error "Vérifications manuelles à effectuer:"
    error "1. aws eks describe-cluster --name $cluster_name --region $REGION"
    error "2. kubectl get nodes"
    exit 1
}

# Fonction pour obtenir l'Account ID AWS
get_account_id() {
    aws sts get-caller-identity --query "Account" --output text
}

# Étape 1: Terraform Plan et Apply
terraform_deployment() {
    step "1. Déploiement de l'infrastructure avec Terraform"
    
    if [ ! -d "$TERRAFORM_DIR" ]; then
        error "Répertoire Terraform '$TERRAFORM_DIR' introuvable"
        exit 1
    fi
    
    cd "$TERRAFORM_DIR"
    
    log "Initialisation de Terraform..."
    terraform init
    
    log "Planification Terraform..."
    terraform plan -out=tfplan
    
    log "Application du plan Terraform..."
    terraform apply tfplan
    
    log "Attente de la finalisation des ressources..."
    sleep 30  # Laisser du temps aux ressources pour être complètement créées
    
    log "Récupération des outputs Terraform..."
    # Créer un fichier temporaire avec tous les outputs
    terraform output -json > ../terraform_outputs.json
    
    success "Infrastructure Terraform déployée avec succès"
    cd ..
}

# Étape 2: Migration vers ECR
migrate_to_ecr() {
    step "2. Migration des images vers ECR"
    
    if [ ! -f "./migrate-to-ecr.sh" ]; then
        error "Script migrate-to-ecr.sh introuvable"
        exit 1
    fi
    
    log "Exécution du script de migration ECR..."
    chmod +x ./migrate-to-ecr.sh
    ./migrate-to-ecr.sh
    
    success "Images migrées vers ECR avec succès"
}

# Étape 3: Mise à jour des manifests Kubernetes
update_kubernetes_manifests() {
    step "3. Mise à jour des manifests Kubernetes"
    
    if [ ! -f "terraform_outputs.json" ]; then
        error "Fichier terraform_outputs.json introuvable"
        exit 1
    fi
    
    # Récupération des valeurs depuis les outputs Terraform
    local account_id=$(jq -r '.account_id.value' terraform_outputs.json)
    local billing_db_host=$(jq -r '.rds_endpoints.value.billing' terraform_outputs.json | sed 's/:5432//')
    local inventory_db_host=$(jq -r '.rds_endpoints.value.inventory' terraform_outputs.json | sed 's/:5432//')
    local billing_db_password=$(jq -r '.rds_passwords.value.billing.result' terraform_outputs.json)
    local inventory_db_password=$(jq -r '.rds_passwords.value.inventory.result' terraform_outputs.json)
    local cluster_name=$(jq -r '.cluster_id.value // "my-eks-cluster"' terraform_outputs.json)
    
    log "Account ID: $account_id"
    log "Billing DB Host: $billing_db_host"
    log "Inventory DB Host: $inventory_db_host"
    log "Cluster Name: $cluster_name"
    
    # Vérifier que les valeurs critiques ont été récupérées
    if [ "$account_id" = "null" ] || [ -z "$account_id" ]; then
        error "Impossible de récupérer l'Account ID depuis les outputs Terraform"
        exit 1
    fi
    
    if [ "$billing_db_host" = "null" ] || [ -z "$billing_db_host" ]; then
        error "Impossible de récupérer l'endpoint de la base de données billing"
        exit 1
    fi
    
    if [ "$inventory_db_host" = "null" ] || [ -z "$inventory_db_host" ]; then
        error "Impossible de récupérer l'endpoint de la base de données inventory"
        exit 1
    fi
    
    if [ "$billing_db_password" = "null" ] || [ -z "$billing_db_password" ]; then
        error "Impossible de récupérer le mot de passe de la base de données billing"
        exit 1
    fi
    
    if [ "$inventory_db_password" = "null" ] || [ -z "$inventory_db_password" ]; then
        error "Impossible de récupérer le mot de passe de la base de données inventory"
        exit 1
    fi
    
    # Configuration kubectl pour EKS
    configure_kubectl "$cluster_name"
    
    # Mise à jour des images dans les deployments
    update_deployment_images "$account_id"
    
    # Mise à jour des secrets
    update_secrets "$billing_db_host" "$inventory_db_host" "$billing_db_password" "$inventory_db_password"
    
    # Mise à jour des configmaps
    update_configmaps "$billing_db_host" "$inventory_db_host"
    
    success "Manifests Kubernetes mis à jour avec succès"
}

# Fonction pour mettre à jour les images dans les deployments
update_deployment_images() {
    local account_id=$1
    local ecr_registry="${account_id}.dkr.ecr.${REGION}.amazonaws.com"
    
    log "Mise à jour des images dans les deployments..."
    
    # Applications à mettre à jour
    local apps=("api-gateway" "billing-app" "inventory-app")
    
    for app in "${apps[@]}"; do
        local deployment_file="${KUBERNETES_DIR}/deployments/${app}.yaml"
        
        if [ -f "$deployment_file" ]; then
            log "  - Mise à jour de $app..."
            
            # Sauvegarder le fichier original
            cp "$deployment_file" "${deployment_file}.backup"
            
            # Remplacer l'image
            sed -i "s|image: malickfama/${app}:latest|image: ${ecr_registry}/${app}:latest|g" "$deployment_file"
            sed -i "s|image: ${ecr_registry}/${app}:latest|image: ${ecr_registry}/${app}:latest|g" "$deployment_file"
            
            success "    ✓ Image mise à jour pour $app"
        else
            warning "    ⚠ Fichier de déploiement non trouvé: $deployment_file"
        fi
    done
}

# Fonction pour mettre à jour les secrets
update_secrets() {
    local billing_db_host=$1
    local inventory_db_host=$2
    local billing_db_password=$3
    local inventory_db_password=$4
    
    log "Mise à jour des secrets..."
    
    local secrets_file="${KUBERNETES_DIR}/secrets/secrets.yaml"
    
    if [ -f "$secrets_file" ]; then
        # Sauvegarder le fichier original
        cp "$secrets_file" "${secrets_file}.backup"
        
        # Construire les URLs de base de données (échapper les caractères spéciaux pour l'URL)
        local billing_db_url="postgresql://postgres:${billing_db_password}@${billing_db_host}:5432/billing_db"
        local inventory_db_url="postgresql://postgres:${inventory_db_password}@${inventory_db_host}:5432/inventory_db"
        
        # Encoder en base64
        local billing_db_password_b64=$(encode_base64 "$billing_db_password")
        local inventory_db_password_b64=$(encode_base64 "$inventory_db_password")
        local billing_db_url_b64=$(encode_base64 "$billing_db_url")
        local inventory_db_url_b64=$(encode_base64 "$inventory_db_url")
        
        log "  - Mise à jour des mots de passe et URLs de base de données..."
        
        # Utiliser perl au lieu de sed pour gérer les caractères spéciaux
        if command_exists perl; then
            # Mettre à jour les secrets avec perl (plus robuste pour les caractères spéciaux)
            perl -i -pe "s|password: [A-Za-z0-9+/]*=*|password: $billing_db_password_b64|g" "$secrets_file"
            perl -i -pe "s|billing_db_url: [A-Za-z0-9+/]*=*|billing_db_url: $billing_db_url_b64|g" "$secrets_file"
            perl -i -pe "s|inventory_db_url: [A-Za-z0-9+/]*=*|inventory_db_url: $inventory_db_url_b64|g" "$secrets_file"
            
            # Pour la deuxième occurrence de password (inventory), utiliser une approche différente
            # Créer un fichier temporaire et traiter ligne par ligne
            local temp_file=$(mktemp)
            local password_count=0
            
            while IFS= read -r line; do
                if [[ "$line" =~ ^[[:space:]]*password:[[:space:]]*[A-Za-z0-9+/]*=*[[:space:]]*$ ]]; then
                    password_count=$((password_count + 1))
                    if [ $password_count -eq 1 ]; then
                        echo "  password: $billing_db_password_b64" >> "$temp_file"
                    elif [ $password_count -eq 2 ]; then
                        echo "  password: $inventory_db_password_b64" >> "$temp_file"
                    else
                        echo "$line" >> "$temp_file"
                    fi
                else
                    echo "$line" >> "$temp_file"
                fi
            done < "$secrets_file"
            
            mv "$temp_file" "$secrets_file"
        else
            # Fallback: créer un nouveau fichier avec les bonnes valeurs
            warning "Perl non disponible, utilisation d'une approche alternative..."
            
            # Créer un fichier temporaire
            local temp_file=$(mktemp)
            local password_count=0
            
            while IFS= read -r line; do
                if [[ "$line" =~ password: ]]; then
                    password_count=$((password_count + 1))
                    if [ $password_count -eq 1 ]; then
                        echo "  password: $billing_db_password_b64" >> "$temp_file"
                    elif [ $password_count -eq 2 ]; then
                        echo "  password: $inventory_db_password_b64" >> "$temp_file"
                    else
                        echo "$line" >> "$temp_file"
                    fi
                elif [[ "$line" =~ billing_db_url: ]]; then
                    echo "  billing_db_url: $billing_db_url_b64" >> "$temp_file"
                elif [[ "$line" =~ inventory_db_url: ]]; then
                    echo "  inventory_db_url: $inventory_db_url_b64" >> "$temp_file"
                else
                    echo "$line" >> "$temp_file"
                fi
            done < "$secrets_file"
            
            mv "$temp_file" "$secrets_file"
        fi
        
        success "    ✓ Secrets mis à jour"
    else
        warning "    ⚠ Fichier secrets non trouvé: $secrets_file"
    fi
}

# Fonction pour mettre à jour les configmaps
update_configmaps() {
    local billing_db_host=$1
    local inventory_db_host=$2
    
    log "Mise à jour des configmaps..."
    
    # Mise à jour de billing-app-config
    local billing_config="${KUBERNETES_DIR}/configmaps/billing-app-config.yaml"
    if [ -f "$billing_config" ]; then
        cp "$billing_config" "${billing_config}.backup"
        
        # Utiliser perl si disponible, sinon une approche alternative
        if command_exists perl; then
            perl -i -pe "s|DB_HOST: \".*\"|DB_HOST: \"$billing_db_host\"|g" "$billing_config"
        else
            # Approche alternative avec awk
            awk -v host="$billing_db_host" '{gsub(/DB_HOST: ".*"/, "DB_HOST: \"" host "\""); print}' "$billing_config" > "$billing_config.tmp" && mv "$billing_config.tmp" "$billing_config"
        fi
        
        success "    ✓ Billing App ConfigMap mis à jour"
    else
        warning "    ⚠ Billing App ConfigMap non trouvé: $billing_config"
    fi
    
    # Mise à jour de inventory-app-config
    local inventory_config="${KUBERNETES_DIR}/configmaps/inventory-app-config.yaml"
    if [ -f "$inventory_config" ]; then
        cp "$inventory_config" "${inventory_config}.backup"
        
        # Utiliser perl si disponible, sinon une approche alternative
        if command_exists perl; then
            perl -i -pe "s|DB_HOST: \".*\"|DB_HOST: \"$inventory_db_host\"|g" "$inventory_config"
        else
            # Approche alternative avec awk
            awk -v host="$inventory_db_host" '{gsub(/DB_HOST: ".*"/, "DB_HOST: \"" host "\""); print}' "$inventory_config" > "$inventory_config.tmp" && mv "$inventory_config.tmp" "$inventory_config"
        fi
        
        success "    ✓ Inventory App ConfigMap mis à jour"
    else
        warning "    ⚠ Inventory App ConfigMap non trouvé: $inventory_config"
    fi
}

# Étape 4: Déploiement Kubernetes
deploy_kubernetes() {
    step "4. Déploiement des ressources Kubernetes"
    
    if [ ! -f "./deploy-kubernetes.sh" ]; then
        error "Script deploy-kubernetes.sh introuvable"
        exit 1
    fi
    
    log "Exécution du script de déploiement Kubernetes..."
    chmod +x ./deploy-kubernetes.sh
    ./deploy-kubernetes.sh
    
    success "Resources Kubernetes déployées avec succès"
}

# Fonction de nettoyage
cleanup() {
    log "Nettoyage des fichiers temporaires..."
    rm -f terraform_outputs.json
    rm -f tfplan
}

# Fonction principale
main() {
    echo -e "${BLUE}================================${NC}"
    echo -e "${BLUE}  DÉPLOIEMENT COMPLET CLOUD     ${NC}"
    echo -e "${BLUE}================================${NC}"
    echo ""
    
    # Vérification des prérequis
    check_prerequisites
    
    # Étapes de déploiement
    terraform_deployment
    migrate_to_ecr
    update_kubernetes_manifests
    deploy_kubernetes
    
    # Nettoyage
    cleanup
    
    echo ""
    echo -e "${GREEN}🎉 DÉPLOIEMENT COMPLET TERMINÉ AVEC SUCCÈS ! 🎉${NC}"
    echo ""
    echo "📋 Résumé des actions effectuées:"
    echo "  ✅ Infrastructure Terraform déployée"
    echo "  ✅ Images migrées vers ECR"
    echo "  ✅ Manifests Kubernetes mis à jour"
    echo "  ✅ Ressources Kubernetes déployées"
    echo ""
    echo "🌐 Pour obtenir l'URL de votre application:"
    echo "  kubectl get ingress -n $NAMESPACE"
    echo ""
    echo "📊 Pour vérifier le statut des pods:"
    echo "  kubectl get pods -n $NAMESPACE"
}

# Gestion des signaux pour le nettoyage
trap cleanup EXIT

# Exécution du script principal
main "$@"