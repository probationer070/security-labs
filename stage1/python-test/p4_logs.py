import json
import sys
import argparse
from collections import Counter
from pathlib import Path


def count_user_actions(log_path: str | Path, target_user: str | None) -> Counter[str]:
    counts: Counter[str] = Counter()

    with Path(log_path).open("r", encoding="utf-8", errors="replace") as f:
        for line_no, raw_line in enumerate(f, start=1):
            line = raw_line.strip()
            if not line:
                # 빈 줄은 조용히 무시하거나 필요시 경고 처리
                continue

            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                print(f"경고: {line_no}번째 줄 건너뜀", file=sys.stderr)
                continue

            # JSON 파싱은 됐지만 기대하는 객체 구조나 필수 키가 깨진 경우 방어
            if not isinstance(record, dict):
                print(f"경고: {line_no}번째 줄 건너뜀", file=sys.stderr)
                continue

            user = record.get("user")
            action = record.get("action")
            if not isinstance(user, str) or not user or not isinstance(action, str) or not action:
                print(f"경고: {line_no}번째 줄 건너뜀", file=sys.stderr)
                continue

            if target_user is not None and user != target_user:
                continue

            counts[user] += 1

    return counts


def main() -> None:
    parser = argparse.ArgumentParser(description="JSON 로그 파일서 사용자별 행동횟수 집계.")
    parser.add_argument("--file", default="logs.jsonl", help="file path for analysis")
    parser.add_argument("--user", default=None, help="특정사용자만 집계")
    args = parser.parse_args()
    try:
        counts = count_user_actions(args.file, args.user)
    except FileNotFoundError:
        print("[Error] Cannot find file in this path : {args.file}", file=sys.stderr)
        sys.exit(1)
    except OSError as e:
        print("[Error] Cannot read file : {e}", file=sys.stderr)
        sys.exit(1)

    # 횟수 내림차순, 동률이면 사용자 이름 오름차순으로 정렬
    for user, count in sorted(counts.items(), key=lambda item: (-item[1], item[0])):
        print(f"{user}: {count}")



if __name__ == "__main__":
    main()
