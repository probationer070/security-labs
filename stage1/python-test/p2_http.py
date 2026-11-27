import requests

urls = [
    "https://example.com",
    "https://no-such-host.invalid",
]

for url in urls:
    try:
        response = requests.get(url, timeout=3)
        print(response.status_code)
        print(response.headers.get("Content-Type", ""))
        print(len(response.content), "Byte")
    except requests.exceptions.RequestException:
        print(f"에러: {url} 접속 실패")
