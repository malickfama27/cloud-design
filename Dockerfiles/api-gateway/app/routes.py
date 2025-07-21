import os
from flask import Blueprint, request, jsonify
from dotenv import load_dotenv
import requests
import json
import pika

load_dotenv()
bp = Blueprint('gateway', __name__)

# server_ip = os.getenv("INVENTORY_SERVER_IP") 
INVENTORY_APP_HOST = os.getenv("INVENTORY_APP_HOST", "inventory-app")
INVENTORY_PORT = os.getenv("INVENTORY_PORT", "8080")
# inventory_server_port = os.getenv("INVENTORY_PORT")
billing_rabbitmq_port = os.getenv("BILLING_RABBITMQ_PORT")

INVENTORY_SERVICE_URL = "http://" + INVENTORY_APP_HOST + ":" + INVENTORY_PORT
RABBITMQ_HOST = os.getenv("RABBITMQ_HOST","rabbit-queue")

@bp.route('/api/movies', methods=['GET', 'POST', 'DELETE'])
@bp.route('/api/movies/<int:id>', methods=['GET', 'PUT', 'DELETE'])
def movies_proxy(id=None):
    if id:
        url = f'{INVENTORY_SERVICE_URL}/api/movies/{id}'
    else:
        url = f'{INVENTORY_SERVICE_URL}/api/movies'
    
    params = request.args.to_dict()
    
    resp = requests.request(
        method=request.method,
        url=url,
        params=params,
        headers={key: value for (key, value) in request.headers if key != 'Host'},
        data=request.get_data(),
        cookies=request.cookies,
        allow_redirects=False)

    excluded_headers = ['content-encoding', 'content-length', 'transfer-encoding', 'connection']
    headers = [(name, value) for (name, value) in resp.raw.headers.items()
               if name.lower() not in excluded_headers]

    response = jsonify(resp.json()) if resp.content else resp.content
    response.status_code = resp.status_code
    response.headers.extend(headers)
    return response

@bp.route('/api/billing', methods=['POST'])
def billing_proxy():
    rabbitmq_user = os.getenv("RABBITMQ_USER", "docker")
    rabbitmq_password = os.getenv("RABBITMQ_PASSWORD", "docker27")
    credentials = pika.PlainCredentials(rabbitmq_user, rabbitmq_password)
    connection = pika.BlockingConnection(pika
                .ConnectionParameters(
                    host = RABBITMQ_HOST,
                    port = billing_rabbitmq_port,
                    credentials = credentials
                    )
                )
    channel = connection.channel()

    channel.queue_declare(queue='billing_queue',durable=True)

    message = json.dumps(request.json)
    channel.basic_publish(exchange='',
        routing_key='billing_queue',
        body=message)
    
    channel.close()
    connection.close()

    return jsonify({"message": "Billing request queued"}), 200