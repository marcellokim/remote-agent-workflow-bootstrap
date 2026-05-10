#!/usr/bin/env python3
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IDENTITY = ROOT / "config" / "identity.yaml"
SCHEMA = ROOT / "config" / "identity.schema.yaml"


def parse_scalar(value):
    if value == "null":
        return None
    if value.startswith('"'):
        return json.loads(value)
    if value.isdigit():
        return int(value)
    return value


def load_simple_yaml(path):
    data = {}
    stack = [(0, data)]
    if not path.exists():
        return data
    for raw in path.read_text().splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        key, _, value = raw.strip().partition(":")
        value = value.strip()
        while stack and indent < stack[-1][0]:
            stack.pop()
        parent = stack[-1][1]
        if value == "":
            parent[key] = {}
            stack.append((indent + 2, parent[key]))
        else:
            parent[key] = parse_scalar(value)
    return data


def dump_simple_yaml(data, indent=0):
    lines = []
    for key, value in data.items():
        prefix = " " * indent
        if isinstance(value, dict):
            lines.append(f"{prefix}{key}:")
            lines.extend(dump_simple_yaml(value, indent + 2))
        elif value is None:
            lines.append(f"{prefix}{key}: null")
        else:
            if isinstance(value, int):
                lines.append(f"{prefix}{key}: {value}")
            else:
                escaped = str(value).replace("\n", " ")
                lines.append(f"{prefix}{key}: {json.dumps(escaped)}")
    return lines


def ensure_identity():
    if not IDENTITY.exists():
        IDENTITY.write_text(SCHEMA.read_text())
    return load_simple_yaml(IDENTITY)


def set_path(data, dotted, value):
    cur = data
    parts = dotted.split(".")
    for part in parts[:-1]:
        cur = cur.setdefault(part, {})
    cur[parts[-1]] = value


def schema_leaf(schema, dotted):
    cur = schema
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return None, False
        cur = cur[part]
    return cur, not isinstance(cur, dict)


def get_path(data, dotted):
    cur = data
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return ""
        cur = cur[part]
    return "" if cur is None else str(cur)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in {"get", "set", "json"}:
        print("usage: identity.py get path | set path value | json path", file=sys.stderr)
        return 2
    data = ensure_identity()
    cmd = sys.argv[1]
    if cmd == "get":
        print(get_path(data, sys.argv[2]))
        return 0
    if cmd == "json":
        print(json.dumps(data, indent=2, sort_keys=True))
        return 0
    if len(sys.argv) < 4:
        print("set requires value", file=sys.stderr)
        return 2
    schema = load_simple_yaml(SCHEMA)
    leaf, allowed = schema_leaf(schema, sys.argv[2])
    if not allowed:
        print(f"unknown identity path: {sys.argv[2]}", file=sys.stderr)
        return 2
    value = parse_scalar(sys.argv[3])
    if isinstance(leaf, int) and isinstance(value, str):
        if not value.isdigit():
            print(f"identity path expects integer: {sys.argv[2]}", file=sys.stderr)
            return 2
        value = int(value)
    set_path(data, sys.argv[2], value)
    IDENTITY.write_text("\n".join(dump_simple_yaml(data)) + "\n")
    print(f"{sys.argv[2]}={sys.argv[3]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
