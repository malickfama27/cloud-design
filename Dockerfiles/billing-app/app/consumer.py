import os
import pika
import json
import logging
from flask import current_app
from app import create_app
from app.models import db, Order
from dotenv import load_dotenv

load_dotenv()

# Configuration des logs
logging.basicConfig(level=logging.INFO, 
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler("billing_consumer.log"),
        logging.StreamHandler()
    ])
logger = logging.getLogger(__name__)

rabbit_mq_host = os.getenv("RABBITMQ_HOST", "rabbit-queue")
rabbit_mq_port = os.getenv('BILLING_RABBITMQ_PORT',5672)

def callback(ch, method, properties, body):
    # Création du contexte d'application
    app = create_app()
    
    with app.app_context():
        try:
            # Journalisation détaillée
            logger.info(f"Message reçu: {body}")
            
            # Conversion du body en dictionnaire
            data = json.loads(body)
            
            # Vérification des données
            logger.info(f"Données du message: {data}")
            
            # Conversion des types si nécessaire
            order = Order(
                user_id=int(data["user_id"]),
                number_of_items=int(data["number_of_items"]),
                total_amount=float(data["total_amount"])
            )
            
            # Débogage avant insertion
            logger.info(f"Tentative d'insertion: {order}")
            
            # Insertion dans la base de données
            db.session.add(order)
            db.session.commit()
            
            # Acquittement et log
            ch.basic_ack(delivery_tag=method.delivery_tag)
            logger.info(f"Commande traitée avec succès. ID: {order.id}")
        
        except json.JSONDecodeError:
            logger.error(f"Erreur de décodage JSON: {body}")
            # Ne pas renvoyer le message si erreur de format
            ch.basic_nack(delivery_tag=method.delivery_tag, requeue=False)
        
        except Exception as e:
            logger.error(f"Erreur lors du traitement du message: {e}")
            # Renvoyer le message dans la queue pour un nouveau traitement
            ch.basic_nack(delivery_tag=method.delivery_tag, requeue=True)

def consume_from_queue():
    max_retries = 10
    retry_count = 0
    retry_delay = 5  # secondes
    
    while retry_count < max_retries:
        try:
            logger.info(f"Tentative de connexion à RabbitMQ ({retry_count+1}/{max_retries})")
            
            # Configuration de la connexion
            rabbitmq_user = os.getenv("RABBITMQ_USER", "docker")
            rabbitmq_password = os.getenv("RABBITMQ_PASSWORD", "docker27")
            credentials = pika.PlainCredentials(rabbitmq_user, rabbitmq_password)
            connection_params = pika.ConnectionParameters(
                credentials=credentials,
                host=rabbit_mq_host,
                port=int(rabbit_mq_port),
                connection_attempts=3,
                retry_delay=2
            )
            
            # Tentative de connexion
            connection = pika.BlockingConnection(connection_params)
            channel = connection.channel()
            
            # Configuration de la queue
            channel.queue_declare(queue='billing_queue', durable=True)
            
            logger.info('Connexion réussie à RabbitMQ - En attente de messages sur billing_queue')
            
            # Configuration du consumer
            channel.basic_consume(queue='billing_queue', on_message_callback=callback)
            
            # Démarrage de la consommation
            channel.start_consuming()
            # Si on arrive ici, c'est que tout fonctionne
            break
            
        except (pika.exceptions.AMQPConnectionError, 
                pika.exceptions.ProbableAuthenticationError, 
                pika.exceptions.ProbableAccessDeniedError) as e:
            retry_count += 1
            logger.warning(f"Échec de connexion: {e}. Nouvelle tentative dans {retry_delay} secondes...")
            import time
            time.sleep(retry_delay)
            
        except Exception as e:
            logger.error(f"Erreur inattendue: {e}")
            break
    
    if retry_count >= max_retries:
        logger.error(f"Impossible de se connecter à RabbitMQ après {max_retries} tentatives")

if __name__ == "__main__":
    consume_from_queue()