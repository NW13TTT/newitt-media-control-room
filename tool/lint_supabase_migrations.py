#!/usr/bin/env python3
"""Cheap replay-safety check for supabase/migrations.

This does not start Postgres or Supabase. It only checks that every
migration file can be replayed as SQL statements: each top-level statement
must end with a semicolon. Dollar-quoted function bodies are ignored.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"


def top_level_statements(sql: str) -> list[str]:
    statements: list[str] = []
    buf: list[str] = []
    i = 0
    n = len(sql)
    in_single = False
    in_double = False
    line_comment = False
    block_comment = False
    dollar_tag: str | None = None

    def flush() -> None:
        text = "".join(buf).strip()
        if text:
            statements.append(text)
        buf.clear()

    while i < n:
        ch = sql[i]
        nxt = sql[i + 1] if i + 1 < n else ""

        if line_comment:
            buf.append(ch)
            if ch == "\n":
                line_comment = False
            i += 1
            continue
        if block_comment:
            buf.append(ch)
            if ch == "*" and nxt == "/":
                buf.append(nxt)
                i += 2
                block_comment = False
                continue
            i += 1
            continue
        if dollar_tag is not None:
            if sql.startswith(dollar_tag, i):
                buf.append(dollar_tag)
                i += len(dollar_tag)
                dollar_tag = None
                continue
            buf.append(ch)
            i += 1
            continue
        if in_single:
            buf.append(ch)
            if ch == "'" and nxt == "'":
                buf.append(nxt)
                i += 2
                continue
            if ch == "'":
                in_single = False
            i += 1
            continue
        if in_double:
            buf.append(ch)
            if ch == '"':
                in_double = False
            i += 1
            continue

        if ch == "-" and nxt == "-":
            buf.append(ch)
            line_comment = True
            i += 1
            continue
        if ch == "/" and nxt == "*":
            buf.append(ch)
            block_comment = True
            i += 1
            continue
        if ch == "'":
            buf.append(ch)
            in_single = True
            i += 1
            continue
        if ch == '"':
            buf.append(ch)
            in_double = True
            i += 1
            continue
        if ch == "$":
            j = i + 1
            while j < n and (sql[j].isalnum() or sql[j] == "_"):
                j += 1
            if j < n and sql[j] == "$":
                dollar_tag = sql[i : j + 1]
                buf.append(dollar_tag)
                i = j + 1
                continue

        if ch == ";":
            buf.append(ch)
            flush()
            i += 1
            continue

        buf.append(ch)
        i += 1

    leftover = "".join(buf).strip()
    if leftover:
        statements.append(leftover)
    return statements


def statement_sql(statement: str) -> str:
    lines = []
    for line in statement.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("--"):
            continue
        lines.append(stripped)
    return "\n".join(lines).strip()


def main() -> int:
    files = sorted(MIGRATIONS.glob("*.sql"))
    if not files:
        print("No migration files found.", file=sys.stderr)
        return 1

    failed = False
    for path in files:
        statements = top_level_statements(path.read_text())
        if not statements:
            print(f"{path.name}: no SQL statements found", file=sys.stderr)
            failed = True
            continue
        for index, statement in enumerate(statements, start=1):
            body = statement_sql(statement)
            if not body:
                continue
            if not body.endswith(";"):
                preview = body.splitlines()[-1][:80]
                print(
                    f"{path.name}: statement {index} is missing a terminating semicolon: {preview}",
                    file=sys.stderr,
                )
                failed = True

    config = ROOT / "supabase" / "config.toml"
    if not config.exists():
        print("supabase/config.toml is missing.", file=sys.stderr)
        failed = True
    else:
        text = config.read_text()
        for name in (
            "create-booking",
            "essex-sumup-sandbox",
            "essex-checkout-maintenance",
        ):
            marker = f"[functions.{name}]"
            if marker not in text or "verify_jwt = false" not in text.split(marker, 1)[1].split("[", 1)[0]:
                print(
                    f"supabase/config.toml must keep {name} at verify_jwt = false.",
                    file=sys.stderr,
                )
                failed = True
            function_file = ROOT / "supabase" / "functions" / name / "index.ts"
            if not function_file.exists():
                print(f"Missing Edge Function source: {function_file}", file=sys.stderr)
                failed = True

    if failed:
        return 1
    print(f"Checked {len(files)} migration files and live Edge Function config.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
