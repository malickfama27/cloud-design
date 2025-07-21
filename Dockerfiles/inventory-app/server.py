import os
from app import create_app

app = create_app()

if __name__ == "__main__":
    server_ip = os.getenv("INVENTORY_SERVER_IP")
    server_port = os.getenv("INVENTORY_PORT")
    app.run(host=server_ip, port=server_port)
