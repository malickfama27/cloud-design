#!/bin/bash

# Démarrer RabbitMQ en arrière-plan
rabbitmq-server -detached

# Attendre que RabbitMQ soit prêt
echo "Attente du démarrage de RabbitMQ..."
until rabbitmqctl status >/dev/null 2>&1; do
  sleep 2
done
echo "RabbitMQ est démarré"

# Créer l'utilisateur et configurer les permissions
echo "Configuration de l'utilisateur ${RABBITMQ_USER}..."
rabbitmqctl add_user ${RABBITMQ_USER} ${RABBITMQ_PASSWORD} || echo "L'utilisateur existe déjà"
rabbitmqctl set_user_tags ${RABBITMQ_USER} administrator
rabbitmqctl set_permissions -p / ${RABBITMQ_USER} ".*" ".*" ".*"
echo "Utilisateur configuré avec succès"

# Arrêter le serveur qui tourne en arrière-plan
rabbitmqctl stop
echo "RabbitMQ arrêté temporairement"

# Redémarrer RabbitMQ au premier plan (pour que Docker puisse suivre le processus)
echo "Redémarrage final de RabbitMQ..."
exec rabbitmq-server