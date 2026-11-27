import socket

host = "127.0.0.1"
port = 8000

with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as client_sock:
  client_sock.settimeout(1.0)
  try:
    client_sock.connect((host, port))
    print(f"{host}:{port} open")
  except OSError as e:
    print(f"{host}:{port} closed ({e.errno})")
