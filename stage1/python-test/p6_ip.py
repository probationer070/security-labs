import sys
import ipaddress

def main():
  if len(sys.argv) < 2:
    print("에러: IP주소를 제대로 입력하세요.")
    exit(1)

  value = sys.argv[1]

  try:
    ip = ipaddress.ip_address(value)
  except ValueError:
    print(f"[Error] : '{value}'는 IP 주소가 아님",)
    return

  if ip.is_loopback:
    kind = "loopback"
  elif ip.is_link_local:
    kind = "링크로컬"
  elif ip.is_private:
    kind = "사설"
  elif ip.is_global:
    kind = "공인"
  else:
    kind = "기타(예약)"

  print(f"{ip}: {kind}")

if __name__ == "__main__":
    main()
