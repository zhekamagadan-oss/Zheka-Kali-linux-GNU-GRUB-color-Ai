#!/usr/bin/env python3
"""Set INI keys while preserving unrelated lines and comments.

Usage: ini_set.py FILE SECTION KEY VALUE [KEY VALUE ...]
"""

from __future__ import annotations

import os
from pathlib import Path
import re
import stat
import sys
import tempfile


def fail(message: str) -> None:
    print(f"ini_set.py: {message}", file=sys.stderr)
    raise SystemExit(2)


def main() -> None:
    args = sys.argv[1:]
    if len(args) < 4 or len(args) % 2 != 0:
        fail("usage: ini_set.py FILE SECTION KEY VALUE [KEY VALUE ...]")

    path = Path(args[0])
    section = args[1]
    pairs = list(zip(args[2::2], args[3::2]))

    if "\n" in section or "\r" in section or "[" in section or "]" in section:
        fail("invalid section name")
    for key, value in pairs:
        if not key or "=" in key or "\n" in key or "\r" in key:
            fail(f"invalid key: {key!r}")
        if "\n" in value or "\r" in value:
            fail(f"newline in value for {key!r}")

    if path.exists():
        raw = path.read_bytes()
        text = raw.decode("utf-8", errors="surrogateescape")
        old_mode = stat.S_IMODE(path.stat().st_mode)
    else:
        text = ""
        old_mode = 0o644

    had_final_newline = text.endswith("\n") or not text
    lines = text.splitlines()
    section_re = re.compile(r"^\s*\[([^\]]+)\]\s*(?:[#;].*)?$")

    section_starts: list[tuple[int, str]] = []
    for idx, line in enumerate(lines):
        match = section_re.match(line)
        if match:
            section_starts.append((idx, match.group(1)))

    start = end = None
    for pos, (idx, name) in enumerate(section_starts):
        if name == section:
            start = idx
            end = section_starts[pos + 1][0] if pos + 1 < len(section_starts) else len(lines)
            break

    if start is None:
        if lines and lines[-1].strip():
            lines.append("")
        lines.append(f"[{section}]")
        start = len(lines) - 1
        end = len(lines)

    for key, value in pairs:
        key_re = re.compile(rf"^(\s*){re.escape(key)}\s*=.*$")
        matches = [idx for idx in range(start + 1, end) if key_re.match(lines[idx])]
        replacement = f"{key}={value}"
        if matches:
            first = matches[0]
            indent = key_re.match(lines[first]).group(1)  # type: ignore[union-attr]
            lines[first] = f"{indent}{replacement}"
            # Remove duplicate definitions of this key in the same section.
            for idx in reversed(matches[1:]):
                del lines[idx]
                end -= 1
        else:
            lines.insert(end, replacement)
            end += 1

    output = "\n".join(lines)
    if had_final_newline or output:
        output += "\n"

    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(output.encode("utf-8", errors="surrogateescape"))
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_name, old_mode)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except FileNotFoundError:
            pass
        raise


if __name__ == "__main__":
    main()
