
# ☁️ Cloud-Design: Déploiement de Microservices sur AWS

## 📋 Table des matières

- [Vue d'ensemble](#-vue-densemble)
- [Architecture](#️-architecture)
- [Prérequis](#-prérequis)
- [Installation](#-installation)
- [Configuration](#-configuration)
- [Déploiement](#-déploiement)
- [Utilisation](#-utilisation)
- [Surveillance et Monitoring](#-surveillance-et-monitoring)
- [Sécurité](#-sécurité)
- [Gestion des coûts](#-gestion-des-coûts)
- [Dépannage](#-dépannage)


---

## 🎯 Vue d'ensemble

Ce projet déploie une architecture de microservices sur Amazon Web Services (AWS) en utilisant les meilleures pratiques DevOps.  
L'application est composée de six microservices conteneurisés orchestrés avec Kubernetes (EKS) et provisionnés via Terraform.

### Objectifs du projet

- ✅ Déploiement d'une architecture microservices scalable
- ✅ Infrastructure as Code (IaC) avec Terraform
- ✅ Conteneurisation avec Docker et orchestration Kubernetes
- ✅ Haute disponibilité et tolérance aux pannes
- ✅ Sécurité renforcée avec VPC privé
- ✅ Surveillance avec CloudWatch
- ✅ Authentification gérée avec AWS Cognito

---

## 🏗️ Architecture

### Schéma d'architecture global

```mermaid
graph TB
    subgraph "Internet"
        User[👤 Utilisateur]
    end

    subgraph "AWS Cloud"
        subgraph "Public Subnet"
            ALB[Application Load Balancer]
            NAT[NAT Gateway]
        end

        subgraph "Private Subnet - EKS Cluster"
            subgraph "Kubernetes Pods"
                API[api-gateway-app:3000]
                INV[inventory-app:8080]
                BILL[billing-app:8080]
                RMQ[RabbitMQ]
            end
        end

        subgraph "Database Subnet (Private)"
            RDS1[(inventory-database PostgreSQL:5432)]
            RDS2[(billing-database PostgreSQL:5432)]
        end

        subgraph "Container Registry"
            ECR[Amazon ECR]
        end

        subgraph "Monitoring"
            CW[CloudWatch]
        end

        subgraph "Security"
            VPC[VPC - Réseau privé]
            IAM[IAM Roles & Policies]
            COGNITO[AWS Cognito]
        end
    end

    User --> ALB
    ALB --> API
    API --> INV
    API --> BILL
    BILL --> RMQ
    INV --> RDS1
    BILL --> RDS2

    ECR -.-> INV
    ECR -.-> BILL
    ECR -.-> API

    CW -.-> INV
    CW -.-> BILL
    CW -.-> API
```

### Architecture détaillée des composants

#### 1. Couche de présentation
- **ALB** : Point d'entrée du trafic
- **AWS Cognito** : Authentification des utilisateurs

#### 2. Couche application
- `api-gateway-app` : Orchestration des requêtes
- `inventory-app` : Gestion des stocks
- `billing-app` : Traitement des paiements
- `RabbitMQ` : Communication asynchrone

#### 3. Couche données
- Bases PostgreSQL dans un subnet privé

#### 4. Infrastructure
- EKS, ECR, VPC, CloudWatch

---

## 📋 Prérequis

### Outils requis

- AWS CLI v2+
- Terraform v1+
- Docker v20+
- kubectl v1.21+
- jq
- bash

### Permissions AWS nécessaires

- EC2, VPC, EKS, RDS, ECR, IAM, CloudWatch, ALB, Route53

### Configuration AWS CLI

```bash
aws configure
# AWS Access Key ID: <votre clé>
# AWS Secret Access Key: <votre secret>
# Default region: us-west-2
# Output format: json
```

### Vérification

```bash
terraform --version
aws --version
docker --version
kubectl version --client
jq --version
aws sts get-caller-identity
```

---

## 🔧 Installation

### 1. Cloner le dépôt

```bash
git clone <votre-repo>
cd cloud-design
```

### 2. Structure du projet

```
cloud-design/
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars
├── kubernetes/
│   ├── deployments/
│   ├── services/
│   ├── configmaps/
│   ├── secrets/
│   └── ingress/
├── scripts/
│   ├── full-deployment.sh
│   ├── migrate-to-ecr.sh
│   └── deploy-kubernetes.sh
└── README.md
```

---

## 🚀 Déploiement

Le déploiement complet est automatisé via le script `full-deployment.sh`.

### Étapes :

1. Rendez le script exécutable :

```bash
chmod +x scripts/full-deployment.sh
```

2. Exécutez le script :

```bash
./scripts/full-deployment.sh
```

3. Le script exécute les actions suivantes :
   - Déploie l’infrastructure AWS avec Terraform
   - Pousse les images Docker dans ECR
   - Met à jour les secrets et configmaps à partir des outputs Terraform
   - Applique les manifests Kubernetes

4. Une fois le déploiement terminé, vérifiez les ressources :

```bash
kubectl get all -n cloud
```

Vous devriez voir les pods, services et déploiements actifs.

---

## 🌐 Utilisation

Pour vérifier que les microservices sont exposés correctement :

### 1. Récupérer l'URL publique de l'ingress :

```bash
kubectl get ingress -n cloud
```

Exemple de sortie :

```
NAME               CLASS    HOSTS   ADDRESS                          PORTS   AGE
api-gateway        <none>   *       a1b2c3d4e5f6g7.us-west-2.elb.amazonaws.com   80      1m
```

Notez l'adresse DNS : `a1b2c3d4e5f6g7.us-west-2.elb.amazonaws.com`

### 2. Tester dans Postman ou navigateur :

- `http://a1b2c3d4e5f6g7.us-west-2.elb.amazonaws.com/api/movie`
- `http://a1b2c3d4e5f6g7.us-west-2.elb.amazonaws.com/api/billing`

Assurez-vous que les routes sont correctement définies dans votre API Gateway / Ingress.

---

## 📊 Surveillance et Monitoring

- **CloudWatch Logs** : journaux des pods Kubernetes
- **Prometheus + Grafana** (si activé) : métriques CPU/mémoire des pods
- **Probes** Kubernetes (`readiness`, `liveness`) configurées dans les deployments

---

## 🔐 Sécurité

- Secrets injectés automatiquement depuis les outputs Terraform
- Bases RDS dans des subnets privés
- IAM roles à privilèges minimaux
- Utilisation possible de HTTPS via certificat ACM et Ingress ALB

---

## 💰 Gestion des coûts

- Instances EC2 t3.medium avec auto scaling (min=1, max=4)
- Pas de services inutilisés lancés manuellement
- Nettoyage automatique des fichiers temporaires

---

## 🧰 Dépannage

- Vérifier si les nodes sont bien prêts :

```bash
kubectl get nodes
```

- Vérifier les logs d’un pod :

```bash
kubectl logs <nom-du-pod> -n cloud
```

- Vérifier les événements récents :

```bash
kubectl describe pod <nom-du-pod> -n cloud
```

---

## 🙋‍♂️ Auteurs

- Aladji Malick LO — DevOps & Cloud Engineer (Spécialisation AWS / Kubernetes)

---

## ✅ Licence

Ce projet est librement utilisable à des fins pédagogiques.
---
