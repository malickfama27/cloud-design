import os
from app import create_app
from app.consumer import consume_from_queue
import threading

app = create_app()

if __name__ == '__main__':
    consumer_thread = threading.Thread(target=consume_from_queue)
    consumer_thread.start()
    server_ip = os.getenv("BILLING_SERVER_IP")
    server_port = os.getenv("BILLING_PORT")
    # app.run(host=server_ip, port=server_port,debug=True)
    app.run(host=server_ip, port = server_port, debug=True)