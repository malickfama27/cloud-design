import os
from app import create_app
from dotenv import load_dotenv

app = create_app()

load_dotenv()

server_ip = os.getenv("GATEWAY_SERVER_IP") 
server_port = os.getenv("APIGATEWAY_PORT")
if __name__ == '__main__':
    app.run(host=server_ip, port=server_port)