#!/usr/bin/env python3
"""Restore selected INI keys while preserving unrelated edits in CURRENT_FILE.

Usage: ini_restore.py ORIGINAL_FILE CURRENT_FILE SECTION KEY [KEY ...]
Pass /dev/null as ORIGINAL_FILE when the file did not exist before installation.
"""

from __future__ import annotations

import os
from pathlib import Path
import re
import stat
import sys
import tempfile
from typing import NoReturn


SECTION_RE = re.compile(r"^\s*\[([^\]]+)\]\s*(?:[#;].*)?$")


def fail(message: str) -> NoReturn:
    print(f"ini_restore.py: {message}", file=sys.stderr)
    raise SystemExit(2)


def decode(raw: bytes) -> tuple[str, str]:
    text = raw.decode("utf-8", errors="surrogateescape")
    newline = "\r\n" if "\r\n" in text else "\n"
    return text, newline


def find_section(lines: list[str], section: str) -> tuple[int, int] | None:
    starts = [(idx, match.group(1)) for idx, line in enumerate(lines) if (match := SECTION_RE.match(line))]
    for pos, (idx, name) in enumerate(starts):
        if name == section:
            end = starts[pos + 1][0] if pos + 1 < len(starts) else len(lines)
            return idx, end
    return None


def key_matches(lines: list[str], start: int, end: int, key: str) -> tuple[re.Pattern[str], list[int]]:
    pattern = re.compile(rf"^\s*{re.escape(key)}\s*=.*$")
    return pattern, [idx for idx in range(start + 1, end) if pattern.match(lines[idx])]


def main() -> None:
    args = sys.argv[1:]
    if len(args) < 4:
        fail("usage: ini_restore.py ORIGINAL_FILE CURRENT_FILE SECTION KEY [KEY ...]")
    original_path = Path(args[0])
    current_path = Path(args[1])
    section = args[2]
    keys = args[3:]
    if not keys or len(set(keys)) != len(keys):
        fail("empty or duplicate key list")
    if any(not key or "=" in key or "\n" in key or "\r" in key for key in keys):
        fail("invalid key name")

    original_raw = original_path.read_bytes() if original_path.exists() else b""
    current_raw = current_path.read_bytes()
    original_text, _ = decode(original_raw)
    current_text, newline = decode(current_raw)
    original_lines = original_text.splitlines()
    lines = current_text.splitlines()
    had_final_newline = current_text.endswith(("\n", "\r")) or not current_text

    original_section = find_section(original_lines, section)
    original_values: dict[str, str | None] = {}
    for key in keys:
        original_line: str | None = None
        if original_section is not None:
            start, end = original_section
            _, matches = key_matches(original_lines, start, end, key)
            if matches:
                original_line = original_lines[matches[0]]
        original_values[key] = original_line

    for key in keys:
        current_section = find_section(lines, section)
        wanted = original_values[key]
        if current_section is None:
            if wanted is None:
                continue
            if lines and lines[-1].strip():
                lines.append("")
            lines.append(f"[{section}]")
            current_section = (len(lines) - 1, len(lines))

        start, end = current_section
        _, matches = key_matches(lines, start, end, key)
        if wanted is None:
            for idx in reversed(matches):
                del lines[idx]
        elif matches:
            lines[matches[0]] = wanted
            for idx in reversed(matches[1:]):
                del lines[idx]
        else:
            lines.insert(end, wanted)

    output = newline.join(lines)
    if had_final_newline and output:
        output += newline
    if output == current_text:
        return

    mode = stat.S_IMODE(current_path.stat().st_mode)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{current_path.name}.", dir=str(current_path.parent))
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(output.encode("utf-8", errors="surrogateescape"))
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_name, mode)
        os.replace(tmp_name, current_path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except FileNotFoundError:
            pass
        raise


if __name__ == "__main__":
    main()
