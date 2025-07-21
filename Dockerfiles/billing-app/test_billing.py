import os
import pika
import psycopg2
import json
import time

server_ip = os.getenv("BILLING_SERVER_IP")

def check_rabbitmq_queue():
    connection = pika.BlockingConnection(pika.ConnectionParameters('localhost'))
    channel = connection.channel()
    
    # Vérifier le nombre de messages dans la queue
    queue_info = channel.queue_declare(queue='billing_queue', passive=True)
    message_count = queue_info.method.message_count
    print(f"Nombre de messages dans la queue: {message_count}")
    
    connection.close()
    return message_count

def test_db_connection():
    try:
        conn = psycopg2.connect(
            dbname="billing_db",
            user="billing_user",
            password="1234",
            host=server_ip
        )
        cur = conn.cursor()
        
        # Vérifier si la table orders existe
        cur.execute("""
            SELECT EXISTS (
                SELECT FROM information_schema.tables 
                WHERE table_name = 'orders'
            );
        """)
        table_exists = cur.fetchone()[0]
        print(f"Table 'orders' existe: {table_exists}")
        
        if table_exists:
            # Vérifier la structure de la table
            cur.execute("""
                SELECT column_name, data_type 
                FROM information_schema.columns 
                WHERE table_name = 'orders';
            """)
            columns = cur.fetchall()
            print("\nStructure de la table orders:")
            for col in columns:
                print(f"- {col[0]}: {col[1]}")
        
        cur.close()
        conn.close()
        return True
    except psycopg2.Error as e:
        print(f"Erreur de connexion à la base de données: {e}")
        return False

def check_database():
    try:
        conn = psycopg2.connect(
            dbname="billing_db",
            user="billing_user",
            password="1234",
            host=server_ip
        )
        cur = conn.cursor()
        
        cur.execute("SELECT * FROM orders ORDER BY id DESC LIMIT 5;")
        rows = cur.fetchall()
        
        print("\nEntrées récentes dans la base de données:")
        for row in rows:
            print(f"ID: {row[0]}, User ID: {row[1]}, Items: {row[2]}, Amount: {row[3]}")
        
        cur.close()
        conn.close()
    except psycopg2.Error as e:
        print(f"Erreur lors de la connexion à la base de données: {e}")

def clean_and_setup_queue():
    connection = pika.BlockingConnection(pika.ConnectionParameters('localhost'))
    channel = connection.channel()
    
    try:
        channel.queue_delete(queue='billing_queue')
        print("Queue existante supprimée")
    except:
        print("Aucune queue à supprimer")
    
    channel.queue_declare(queue='billing_queue', durable=False)
    print("Queue recréée avec succès")
    
    connection.close()

def test_publish_message():
    connection = pika.BlockingConnection(pika.ConnectionParameters('localhost'))
    channel = connection.channel()
    
    test_messages = [
       
        {
            "user_id": "7",
            "number_of_items": "6",
            "total_amount": "6"
        }
    ]
    
    for message in test_messages:
        channel.basic_publish(
            exchange='',
            routing_key='billing_queue',
            body=json.dumps(message)
        )
        print(f"Message publié: {message}")
    
    connection.close()

def run_tests():
    print("=== Début des tests de l'API de facturation ===\n")
    
    try:
        # Vérification de la base de données
        print("Test préliminaire: Vérification de la base de données")
        if not test_db_connection():
            return
            
        # Nettoyage et configuration
        print("\nÉtape 1: Nettoyage et configuration de la queue")
        clean_and_setup_queue()
        
        # Publication des messages
        print("\nÉtape 2: Publication des messages dans RabbitMQ")
        test_publish_message()
        
        # Vérification des messages dans la queue
        print("\nÉtape 3: Vérification de la queue RabbitMQ")
        initial_count = check_rabbitmq_queue()
        
        # Vérification de la base de données
        print("\nÉtape 4: Première vérification de la base de données")
        check_database()
        
        # Attendre et revérifier
        print("\nÉtape 5: Attente de 5 secondes...")
        time.sleep(5)
        
        print("\nÉtape 6: Vérification finale")
        final_count = check_rabbitmq_queue()
        print(f"Messages restants dans la queue: {final_count}")
        check_database()
        
    except pika.exceptions.AMQPConnectionError:
        print("❌ Erreur: Impossible de se connecter à RabbitMQ")
    except Exception as e:
        print(f"❌ Erreur inattendue: {e}")

if __name__ == "__main__":
    run_tests()