import sys
import time
import errno
import socket
import argparse
import ipaddress

from concurrent.futures import ThreadPoolExecutor

ALLOWED_TARGETS = {"127.0.0.1"}

def check_port(host: str, port: int, timeout: float = 1.0) -> str:
  with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
    sock.settimeout(timeout)
    result = sock.connect_ex((host, port))
    
    if result == 0:
      port_status = "open"
    elif result == errno.ECONNREFUSED:
      port_status = "closed"
    else:
      port_status = "filtered"
  return port_status

# print(check_port("127.0.0.1", 8000, 1.0))   # open
# print(check_port("127.0.0.1", 7999, 1.0))   # closed

# 다중 포트 리스트화
def parse_ports(text: str) -> list:
  if not isinstance(text, str) or not text.strip():
    raise ValueError("포트 문자열이 비어 있습니다.")
  
  def parse_single_port(raw: str) -> int:
    token = raw.strip()
    if not token.isdigit():
      raise ValueError(f"숫자가 아님 ('{raw}')")
    port = int(token)
    if not (1 <= port <= 65535):
      raise ValueError(f"포트는 1~65535 범위여야 함 ('{port}')")
    return port
  
  ports: set[int] = set()

  for raw_part in text.split(","):
    part = raw_part.strip()
    if not part:
      raise ValueError("빈 포트 항목이 있습니다.")

    if "-" in part:
      bounds = part.split("-")
      if len(bounds) != 2:
        raise ValueError(f"잘못된 포트 범위 형식 ('{part}')")
      start = parse_single_port(bounds[0])
      end = parse_single_port(bounds[1])
      if start > end:
        raise ValueError(f"시작({start})이 끝({end})보다 큼")
      ports.update(range(start, end + 1))
    else:
      ports.add(parse_single_port(part))

  return sorted(ports)

def main() -> None:
  parser = argparse.ArgumentParser(description="포트 상태 확인")
  parser.add_argument("host", type=str, help="대상 IP")
  parser.add_argument("--ports", type=str, default="1-1024", help="포트 번호 또는 범위 (예: '80,443,8000-8005')")
  parser.add_argument("--timeout", type=float, default=1.0, help="연결 타임아웃 (초)")
  parser.add_argument("--workers", type=int, default=4, help="동시 작업자 수 (멀티스레딩)")
  args = parser.parse_args()
  try:
    ports = parse_ports(args.ports)
  except ValueError as e:
    print(f"Error: {e}", file=sys.stderr)
    sys.exit(1)
  
  if args.host not in ALLOWED_TARGETS:
    print(f"Error: host must be one of {ALLOWED_TARGETS} (got '{args.host}')", file=sys.stderr)
    sys.exit(1)
  
  start = time.perf_counter()
  if wokers := args.workers < 1 or args.workers > 100:
    print(f"Error: workers must be >= 1 and <= 100 (got {args.workers})", file=sys.stderr)
    sys.exit(1)
  
  with ThreadPoolExecutor(max_workers=args.workers) as executor:
    futures = []
    for port in ports:
      future = executor.submit(check_port, args.host, port, args.timeout)
      futures.append((port, future))

    for port, future in futures:
      status = future.result()
      print(f"{args.host}:{port} - {status}")

  end = time.perf_counter()
  print(f"Elapsed time: {end - start:.2f} seconds", file=sys.stderr)

if __name__ == "__main__":
    main()
