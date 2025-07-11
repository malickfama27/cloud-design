#!/bin/bash

REGION="eu-west-1"
ACCOUNT_ID=$(aws sts get-caller-identity --query "Account" --output text)

APPS=("inventory-app" "billing-app" "api-gateway")
DOCKERHUB_USER="malickfama"

aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com

for APP in "${APPS[@]}"; do
    echo "Migrating $APP..."

    docker pull $DOCKERHUB_USER/$APP:latest
    docker tag $DOCKERHUB_USER/$APP:latest $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$APP:latest
    docker push $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$APP:latest
done

echo "✅ Migration terminée."
