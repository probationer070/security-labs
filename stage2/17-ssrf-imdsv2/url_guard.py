import ipaddress
import socket
from urllib.parse import urlsplit


# 한계:
# - DNS 리바인딩: 검사할 때와 실제 요청할 때 IP가 달라질 수 있습니다.
# - 리다이렉트: 허용된 사이트가 169.254.169.254로 다시 보낼 수 있습니다.
def check_url(url: str) -> tuple[bool, str]:
    try:
        parts = urlsplit(url)
    except ValueError:
        return (False, "invalid url")

    # TODO 1: 스킴이 http, https가 아니면 (False, 이유)
    scheme = (parts.scheme or "").lower()
    if scheme not in {"http", "https"}:
        return (False, f"unsupported scheme: {parts.scheme or '(none)'}")

    # TODO 2: hostname이 없으면 (False, 이유)
    hostname = parts.hostname
    if not hostname:
        return (False, "missing hostname")

    # TODO 3: getaddrinfo로 IP 집합 만들기. gaierror / ValueError가 나면 (False, 이유)
    try:
        infos = socket.getaddrinfo(hostname, None)
    except (socket.gaierror, ValueError) as exc:
        return (False, f"dns lookup failed ({hostname}): {exc}")

    # IPv6 링크 로컬 주소 등에 붙는 zone id(%...) 제거 후 중복 제거
    ips = {info[4][0].split("%", 1)[0] for info in infos if info and info[4]}
    if not ips:
        return (False, f"no resolved IP for {hostname}")

    # TODO 4: IP를 하나씩 검사해 위험하면 바로 (False, "종류 IP")
    #   is_loopback, is_link_local, is_private,
    #   is_multicast, is_reserved, is_unspecified, non-global
    checks = [
        ("loopback", lambda addr: addr.is_loopback),
        ("link-local", lambda addr: addr.is_link_local),
        ("private", lambda addr: addr.is_private),
        ("multicast", lambda addr: addr.is_multicast),
        ("reserved", lambda addr: addr.is_reserved),
        ("unspecified", lambda addr: addr.is_unspecified),
        ("non-global", lambda addr: not addr.is_global),
    ]

    for text in sorted(ips):
        ip = ipaddress.ip_address(text)
        for label, predicate in checks:
            if predicate(ip):
                return (False, f"{label} {text}")

    # TODO 5: 전부 통과하면 (True, IP 목록 문자열)
    return (True, ", ".join(sorted(ips)))


if __name__ == "__main__":
    for url in [
        "http://169.254.169.254/latest/meta-data/",
        "http://127.0.0.1:8080/",
        "http://[::1]/",
        "http://2852039166/",
        "http://localhost/",
        "file:///etc/passwd",
        "http://10.0.1.5/",
        "http://100.100.100.200/",
        "http://[::1",
        "http://a..b/",
        "https://example.com/",
    ]:
        print(url, "->", check_url(url))