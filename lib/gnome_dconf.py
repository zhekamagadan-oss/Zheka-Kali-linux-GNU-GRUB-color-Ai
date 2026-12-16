#!/usr/bin/env python3
"""Back up, apply, and restore only the GNOME wallpaper keys touched by the kit.

The script must run as the desktop user (never as root).  Backup JSON is written
on stdout; restore reads that JSON from stdin so the root-owned state directory
does not need to be readable by the desktop user.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
import shutil
import subprocess
import sys
from typing import Any, NoReturn


@dataclass(frozen=True)
class WallpaperKey:
    schema: str
    key: str
    setting: str

    @property
    def path(self) -> str:
        return "/" + self.schema.replace(".", "/") + "/" + self.key


# picture-uri-dark was removed from org.gnome.desktop.screensaver (and is not
# present in GNOME 51).  Key discovery below handles both older and newer schemas.
WALLPAPER_KEYS = (
    WallpaperKey("org.gnome.desktop.background", "picture-uri", "uri"),
    WallpaperKey("org.gnome.desktop.background", "picture-uri-dark", "uri"),
    WallpaperKey("org.gnome.desktop.background", "picture-options", "zoom"),
    WallpaperKey("org.gnome.desktop.screensaver", "picture-uri", "uri"),
    WallpaperKey("org.gnome.desktop.screensaver", "picture-uri-dark", "uri"),
    WallpaperKey("org.gnome.desktop.screensaver", "picture-options", "zoom"),
)
KNOWN_PATHS = {item.path: item for item in WALLPAPER_KEYS}


def fail(message: str) -> NoReturn:
    print(f"gnome_dconf.py: {message}", file=sys.stderr)
    raise SystemExit(1)


def command_environment() -> dict[str, str]:
    env = os.environ.copy()
    env["GSETTINGS_BACKEND"] = "dconf"
    env.setdefault("LC_ALL", "C.UTF-8")
    return env


def run_command(args: list[str]) -> subprocess.CompletedProcess[str]:
    try:
        proc = subprocess.run(
            args,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="surrogateescape",
            env=command_environment(),
            check=False,
        )
    except OSError as exc:
        fail(f"не удалось запустить {args[0]}: {exc}")
    if proc.returncode != 0:
        detail = proc.stderr.strip() or proc.stdout.strip() or f"код {proc.returncode}"
        fail(f"{' '.join(args[:3])}: {detail}")
    return proc


def schema_keys() -> dict[str, set[str]]:
    result: dict[str, set[str]] = {}
    for schema in dict.fromkeys(item.schema for item in WALLPAPER_KEYS):
        proc = subprocess.run(
            ["gsettings", "list-keys", schema],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            encoding="utf-8",
            env=command_environment(),
            check=False,
        )
        if proc.returncode == 0:
            result[schema] = {line.strip() for line in proc.stdout.splitlines() if line.strip()}
        else:
            result[schema] = set()
    return result


def available_items(keys: dict[str, set[str]]) -> list[WallpaperKey]:
    return [item for item in WALLPAPER_KEYS if item.key in keys.get(item.schema, set())]


def require_desktop_schema(keys: dict[str, set[str]]) -> None:
    required = ("picture-uri", "picture-options")
    missing = [key for key in required if key not in keys.get("org.gnome.desktop.background", set())]
    if missing:
        fail("схема org.gnome.desktop.background недоступна или неполна: " + ", ".join(missing))


def read_raw(path: str) -> str | None:
    raw = run_command(["dconf", "read", path]).stdout
    if raw == "":
        return None
    # dconf CLI terminates a serialized GVariant with one line feed.  Newlines
    # inside strings are escaped by GVariant and therefore remain untouched.
    if raw.endswith("\n"):
        raw = raw[:-1]
    return raw


def gvariant_string(value: str) -> str:
    if any(char in value for char in ("\x00", "\n", "\r")):
        fail("недопустимый управляющий символ в строковом значении")
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def check_tools() -> None:
    for tool in ("gsettings", "dconf"):
        if shutil.which(tool) is None:
            fail(f"не найдена команда {tool}")


def do_check() -> None:
    check_tools()
    keys = schema_keys()
    require_desktop_schema(keys)
    # Verify that the user's dconf database is readable before the installer
    # starts changing boot files.
    read_raw(WALLPAPER_KEYS[0].path)


def do_backup() -> None:
    check_tools()
    keys = schema_keys()
    require_desktop_schema(keys)
    values: list[dict[str, Any]] = []
    for item in available_items(keys):
        raw = read_raw(item.path)
        values.append(
            {
                "path": item.path,
                "set": raw is not None,
                "value": raw,
            }
        )
    json.dump({"format": 1, "values": values}, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")


def desired_value(item: WallpaperKey, uri: str) -> str:
    return uri if item.setting == "uri" else "zoom"


def do_apply(uri: str) -> None:
    if not uri.startswith("file:///"):
        fail("ожидался локальный file:/// URI")
    check_tools()
    keys = schema_keys()
    require_desktop_schema(keys)
    for item in available_items(keys):
        serialized = gvariant_string(desired_value(item, uri))
        run_command(["gsettings", "set", item.schema, item.key, serialized])
        effective = run_command(["gsettings", "get", item.schema, item.key]).stdout.strip()
        if effective != serialized:
            fail(f"не удалось проверить {item.schema} {item.key}: получено {effective!r}")
        if read_raw(item.path) is None:
            fail(f"значение {item.path} не сохранено в пользовательской базе dconf")


def load_backup() -> list[dict[str, Any]]:
    try:
        document = json.load(sys.stdin)
    except (json.JSONDecodeError, UnicodeError) as exc:
        fail(f"повреждена резервная копия GNOME: {exc}")
    if not isinstance(document, dict) or document.get("format") != 1:
        fail("неподдерживаемый формат резервной копии GNOME")
    values = document.get("values")
    if not isinstance(values, list) or not values:
        fail("пустая резервная копия GNOME")

    seen: set[str] = set()
    validated: list[dict[str, Any]] = []
    for entry in values:
        if not isinstance(entry, dict):
            fail("некорректная запись резервной копии GNOME")
        path = entry.get("path")
        is_set = entry.get("set")
        value = entry.get("value")
        if path not in KNOWN_PATHS or path in seen or not isinstance(is_set, bool):
            fail(f"недопустимый ключ резервной копии: {path!r}")
        if (is_set and not isinstance(value, str)) or (not is_set and value is not None):
            fail(f"некорректное значение резервной копии для {path}")
        seen.add(path)
        validated.append({"path": path, "set": is_set, "value": value})
    return validated


def do_restore() -> None:
    check_tools()
    values = load_backup()
    keys = schema_keys()
    for entry in values:
        path: str = entry["path"]
        item = KNOWN_PATHS[path]
        is_available = item.key in keys.get(item.schema, set())
        if entry["set"]:
            raw: str = entry["value"]
            if is_available:
                run_command(["gsettings", "set", item.schema, item.key, raw])
            else:
                run_command(["dconf", "write", path, raw])
        else:
            run_command(["dconf", "reset", path])

        restored = read_raw(path)
        expected: str | None = entry["value"] if entry["set"] else None
        if restored != expected:
            fail(f"проверка восстановления {path} не пройдена")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("check", help="verify GNOME schemas and dconf access")
    subparsers.add_parser("backup", help="write a per-key backup JSON to stdout")
    apply_parser = subparsers.add_parser("apply", help="apply a local wallpaper URI")
    apply_parser.add_argument("--uri", required=True)
    subparsers.add_parser("restore", help="restore backup JSON read from stdin")
    args = parser.parse_args()

    if os.geteuid() == 0:
        fail("настройки GNOME должны изменяться от имени пользователя сеанса, не root")

    if args.command == "check":
        do_check()
    elif args.command == "backup":
        do_backup()
    elif args.command == "apply":
        do_apply(args.uri)
    elif args.command == "restore":
        do_restore()


if __name__ == "__main__":
    main()
