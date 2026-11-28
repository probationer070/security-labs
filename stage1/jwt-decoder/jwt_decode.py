
import argparse
import base64
import binascii
import hashlib
import json
import re
import sys
import time
import hmac

from datetime import datetime, timezone


# 경고 출력에서 일반적으로 알려진 알고리즘
KNOWN_ALGS = {"HS256", "RS256", "ES256"}

# 실제 서명 검증에 사용할 서버 지정 알고리즘
VERIFY_ALG = "HS256"

# 민감한 키 이름 검사
SENSITIVE_KEYS = ("password", "secret")


def b64url_decode(text) -> bytes:
    # re.fullmatch(r'[A-Za-z0-9_-]*', text)로 base64url 형식인지 확인한다.
    if not re.fullmatch(r'[A-Za-z0-9_-]*', text):
        raise ValueError("base64url이 아님")

    # base64url 디코딩을 위해 필요한 패딩을 추가한다.
    # 음수를 왜 나누나? 파이썬은 음수 나머지 연산에서 나머지가 항상 양수가 되도록 처리한다.
    padding = "=" * (-len(text) % 4)

    try:
        # base64.urlsafe_b64decode는 base64url 형식의 문자열을 디코딩한다.
        return base64.urlsafe_b64decode(text + padding)
    except binascii.Error:
        raise ValueError("base64url이 아님")


def decode_jwt(token) -> tuple[dict, dict, str, str]:
    parts = token.split(".")

    if len(parts) != 3:
        raise ValueError(
            f"JWT는 점으로 나뉜 3부분이어야 함 ({len(parts)}부분)"
        )

    try:
        header_bytes = b64url_decode(parts[0])
    except ValueError:
        raise ValueError("header가 base64url이 아님")

    try:
        payload_bytes = b64url_decode(parts[1])
    except ValueError:
        raise ValueError("payload가 base64url이 아님")

    try:
        header = json.loads(header_bytes)
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise ValueError("header가 JSON이 아님")

    try:
        payload = json.loads(payload_bytes)
    except (json.JSONDecodeError, UnicodeDecodeError):
        raise ValueError("payload가 JSON이 아님")

    if not isinstance(header, dict):
        raise ValueError("header가 JSON 객체({...})가 아님")
    if not isinstance(payload, dict):
        raise ValueError("payload가 JSON 객체({...})가 아님")
    
    # 원본 토큰의 header.payload를 보존한다.
    signing_input = f"{parts[0]}.{parts[1]}"

    return header, payload, parts[2], signing_input

def verify_signature(header, signature, signing_input, secret):
    """서버가 허용한 HS256 알고리즘으로 서명을 검증한다."""
    alg = header.get("alg")
    
    # 토큰에 적힌 alg가 HS256이 아니면 거부
    if alg != VERIFY_ALG:
        raise ValueError(f"허용되지 않은 알고리즘")
    
    if not signature:
        raise ValueError("서명 부분이 비어 있음")
    
    try:
        supplied_signature = b64url_decode(signature)
    except ValueError:
        raise ValueError("서명 형식이 올바르지 않음")

    expected_signature = hmac.new(
        secret.encode("utf-8"),
        signing_input.encode("ascii"),
        hashlib.sha256
    ).digest()
    
    # 일반 == 대신 타이밍 공격에 안전한 비교 함수 사용
    if not hmac.compare_digest(
        expected_signature,
        supplied_signature
    ):
        raise ValueError("내용이 바뀌었거나 키가 다름")

    return True



def print_time_claims(payload):
    for claim in ("iat", "nbf", "exp"):
        if claim not in payload:
            continue

        value = payload[claim]

        if isinstance(value, bool) or not isinstance(value, (int, float)):
            print(
                f"Warning: {claim} 값이 숫자가 아님",
                file=sys.stderr
            )
            continue

        try:
            dt = datetime.fromtimestamp(value, tz=timezone.utc)
            formatted = dt.strftime("%Y-%m-%d %H:%M:%S UTC")
        except (ValueError, OverflowError, OSError):
            print(
                f"Warning: {claim} 시간 값이 유효하지 않음",
                file=sys.stderr
            )
            continue

        if claim == "exp":
            status = "EXPIRED" if value < time.time() else "VALID"
            print(f"      {claim}: {formatted}  → {status}")
        else:
            print(f"      {claim}: {formatted}")


def check_warnings(header, payload, signature):
    """JWT의 보안상 의심스러운 요소를 검사한다."""

    alg = header.get("alg")

    if alg is None:
        print("경고: alg 없음", file=sys.stderr)
    elif not isinstance(alg, str):
        print(
            f"경고: alg가 문자열이 아님 ({type(alg).__name__})",
            file=sys.stderr
        )
    elif alg.lower() == "none":
        print(
            "경고: alg가 none — 서명 없는 토큰 (서버는 반드시 거부해야 함)",
            file=sys.stderr
        )
    elif alg not in KNOWN_ALGS:
        print(
            f"경고: 예상하지 못한 알고리즘 ({alg})",
            file=sys.stderr
        )

    if signature == "":
        print("경고: 서명 부분이 비어 있음", file=sys.stderr)

    if "exp" not in payload:
        print("경고: exp 없음 — 만료 시간이 지정되지 않음", file=sys.stderr)

    # 중첩된 JSON 객체까지 검사
    def find_sensitive_keys(obj):
        if isinstance(obj, dict):
            for key, value in obj.items():
                if any(
                    word in key.lower()
                    for word in SENSITIVE_KEYS
                ):
                    return True
                if find_sensitive_keys(value):
                    return True

        elif isinstance(obj, list):
            return any(find_sensitive_keys(item) for item in obj)

        return False

    if find_sensitive_keys(payload):
        print(
            "경고: 비밀 값을 담은 토큰 (누구나 읽을 수 있음)",
            file=sys.stderr
        )


def main():
    parser = argparse.ArgumentParser(
        description="JWT Decoder and Security Warning Checker"
    )
    parser.add_argument("token", help="JWT token")
    parser.add_argument("--secret", help="Secret key for signature verification (optional)")
    args = parser.parse_args()

    try:
        header, payload, signature, signing_input = decode_jwt(args.token)
 
        # --secret 옵션이 제공되면 서명 검증을 수행한다.
        if args.secret is not None:
            try:
                verify_signature(header, signature, signing_input, args.secret)
                print("✅ 서명 검증 성공 — HS256")
            except ValueError as e:
                print(f"❌ 서명 검증 실패: {e}")
                sys.exit(1)

        else:
            print("⚠ 디코딩만 했음 — 서명 검증 아님")
            
        print("[header] ", json.dumps(header, ensure_ascii=False))
        print("[payload]", json.dumps(payload, ensure_ascii=False))

        print_time_claims(payload)
        check_warnings(header, payload, signature)

    except ValueError as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
