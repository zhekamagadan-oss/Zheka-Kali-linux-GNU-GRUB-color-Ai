#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Цвет заставки Kali — нативное приложение для смены цвета комплекта.

Главное меню → «Цвет заставки Kali»: графическое окно со списком всех
15 цветов, без командной строки. Выбор запускает установщик комплекта
с флагом --color под pkexec (потребуется пароль root); цвет применяется
к заставке Plymouth, экранам входа и обоям рабочего стола. GRUB остаётся
чёрно-белым. Для работы приложению нужен системный мини-комплект в
/usr/local/share/kali-custom-wallpaper-kit (кладёт установщик).

Режимы:
  (без аргументов)   графическое окно GTK3 (нужны python3-gi, gir1.2-gtk-3.0)
  --list             печатает slug=название для всех 15 цветов
  --current          печатает цвет из state.conf (color=slug, name=название)
  --apply SLUG       запускает установщик --color SLUG под pkexec;
                     если задан KCB_ROOT — печатает команду без запуска
                     (безroot-тесты, как KALI_GRUB_ROOT у редактора)
"""

import colorsys
import os
import re
import subprocess
import sys
import threading

APP_TITLE = "Цвет заставки Kali"
KIT_SYS_DIR_NAME = "kali-custom-wallpaper-kit"

# Порядок и состав совпадают с KIT_SLUGS установщика (1..15).
KIT_COLORS = (
    ("red", "красный"), ("orange", "оранжевый"), ("yellow", "жёлтый"),
    ("green", "зелёный"), ("emerald", "изумрудный"), ("cyan", "голубой"),
    ("blue", "синий"), ("violet", "фиолетовый"), ("white", "белый"),
    ("lime", "салатовый"), ("amber", "янтарный"), ("teal", "бирюзовый"),
    ("indigo", "индиго"), ("magenta", "пурпурный"), ("pink", "розовый"),
)

# Оттенок образца цвета — совпадает с TARGETS tools/build_color_variants.py.
SWATCH_HUE = {
    "red": 0, "orange": 30, "yellow": 60, "green": 120, "emerald": 142,
    "cyan": 180, "blue": 220, "violet": 270, "white": None, "lime": 90,
    "amber": 45, "teal": 165, "indigo": 245, "magenta": 300, "pink": 330,
}


def root_prefix():
    return os.environ.get("KCB_ROOT") or "/"


def path_state():
    return os.path.join(root_prefix(), "var/lib",
                        "kali-custom-wallpaper", "state.conf")


def kit_installer_path():
    return os.path.join(root_prefix(), "usr/local/share", KIT_SYS_DIR_NAME,
                        "Изменение-фона-загрузчика.sh")


def kit_installer():
    p = kit_installer_path()
    return p if os.path.isfile(p) and os.access(p, os.X_OK) else None


def current_color():
    try:
        with open(path_state(), encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return ""
    m = re.search(r"^KIT_COLOR=(\S+)", text, re.M)
    if m and m.group(1) in {slug for slug, _ in KIT_COLORS}:
        return m.group(1)
    return ""


def color_name(slug):
    for s, n in KIT_COLORS:
        if s == slug:
            return n
    return slug


def build_command(slug):
    return ["pkexec", kit_installer_path(), "--color", slug]


# ------------------------------------------------------------ графическое окно
def run_gui():
    # Сбои импорта и создания окна уходят в _failure_report(): без терминала
    # падение не должно быть молчаливым (2.9.7).
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk, GdkPixbuf, GLib

    def swatch_pixbuf(slug, size=18):
        hue = SWATCH_HUE[slug]
        if hue is None:
            r, g, b = 0.93, 0.93, 0.95
        else:
            r, g, b = colorsys.hsv_to_rgb(hue / 360.0, 0.85, 0.95)
        px = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, True, 8,
                                  size, size)
        px.fill((int(round(r * 255)) << 24) |
                (int(round(g * 255)) << 16) |
                (int(round(b * 255)) << 8) | 0xFF)
        return px

    class ColorWindow(Gtk.Window):
        def __init__(self):
            super().__init__(title=APP_TITLE)
            self.set_border_width(14)
            # 2.9.9: окно компактное по умолчанию и МОЖНО менять в размерах
            # (раньше set_resizable(False) + широкая подсказка = монолит 1037 px).
            self.set_resizable(True)
            self.set_position(Gtk.WindowPosition.CENTER)
            self.connect("destroy", Gtk.main_quit)
            self._busy = False
            self._radios = {}

            header = Gtk.Label(xalign=0)
            header.set_markup("<b>Цвет комплекта</b> — заставка, экран входа "
                              "и рабочий стол")
            header.set_line_wrap(True)
            header.set_max_width_chars(31)

            rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            group = None
            for slug, name in KIT_COLORS:
                row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,
                              spacing=10)
                radio = Gtk.RadioButton.new_from_widget(group)
                if group is None:
                    group = radio
                lbl = Gtk.Label(label=name, xalign=0)
                lbl.set_size_request(110, -1)
                frame = Gtk.Frame()
                frame.set_shadow_type(Gtk.ShadowType.ETCHED_IN)
                frame.add(Gtk.Image.new_from_pixbuf(swatch_pixbuf(slug)))
                row.pack_start(radio, False, False, 0)
                row.pack_start(lbl, False, False, 0)
                row.pack_start(frame, False, False, 0)
                rows.pack_start(row, False, False, 0)
                self._radios[slug] = radio

            self.status = Gtk.Label(xalign=0)
            # перенос обязателен: без него max_width_chars не действует,
            # и фолбэк-текст статуса тянул окно до 396 px (2.9.9)
            self.status.set_line_wrap(True)
            self.status.set_max_width_chars(34)
            self.apply_btn = Gtk.Button(label="Применить")
            self.apply_btn.get_style_context().add_class("suggested-action")
            self.apply_btn.connect("clicked", self.on_apply)
            btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,
                              spacing=8)
            btn_box.pack_end(self.apply_btn, False, False, 0)

            hint = Gtk.Label(xalign=0)
            hint.set_line_wrap(True)
            hint.set_max_width_chars(39)
            hint.set_markup(
                "<small>Смена цвета пересоберёт заставку и экраны входа — "
                "займёт минуты и попросит пароль root. GRUB чёрно-белый. "
                "После применения перезагрузитесь.</small>")

            grid = Gtk.Grid(row_spacing=10, column_spacing=10)
            grid.attach(header, 0, 0, 1, 1)
            grid.attach(rows, 0, 1, 1, 1)
            grid.attach(self.status, 0, 2, 1, 1)
            grid.attach(btn_box, 0, 3, 1, 1)
            grid.attach(hint, 0, 4, 1, 1)
            self._header, self._hint = header, hint
            self.add(grid)

            cur = current_color() or "emerald"
            if cur in self._radios:
                self._radios[cur].set_active(True)
            self.refresh_status()

        def selected(self):
            for slug, radio in self._radios.items():
                if radio.get_active():
                    return slug
            return ""

        def refresh_status(self):
            cur = current_color()
            if cur:
                self.status.set_text("Сейчас: %s" % color_name(cur))
                if not self._radios[cur].get_active():
                    self._radios[cur].set_active(True)
            else:
                self.status.set_text(
                    "Сейчас: цвет не записан (комплект не установлен?)")

        def _set_busy(self, busy):
            self._busy = busy
            self.apply_btn.set_sensitive(not busy)
            for radio in self._radios.values():
                radio.set_sensitive(not busy)

        def on_apply(self, _btn):
            if self._busy:
                return
            slug = self.selected()
            if not slug:
                return
            if not kit_installer():
                self._message(
                    Gtk.MessageType.ERROR,
                    "Системный комплект не найден:\n%s\n\n"
                    "Установите комплект заново из архива новой версии — "
                    "и приложение снова сможет менять цвет."
                    % kit_installer_path())
                return
            self._set_busy(True)
            self.status.set_text("Применяется цвет «%s»…" % color_name(slug))
            cmd = build_command(slug)

            def worker():
                try:
                    proc = subprocess.Popen(
                        cmd, stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT)
                    out, _ = proc.communicate()
                    rc = proc.returncode
                    tail = (out or b"").decode("utf-8", "replace")[-4000:]
                except Exception as exc:  # noqa: BLE001
                    rc, tail = 127, str(exc)
                GLib.idle_add(self._done, rc, tail)

            threading.Thread(target=worker, daemon=True).start()

        def _done(self, rc, tail):
            self._set_busy(False)
            self.refresh_status()
            if rc == 0:
                self._message(
                    Gtk.MessageType.INFO,
                    "Цвет применён: %s.\n\nПерезагрузитесь — новый цвет "
                    "появится на заставке, входе и рабочем столе."
                    % color_name(current_color() or "?"))
            elif rc in (126, 127):
                self._message(Gtk.MessageType.WARNING,
                              "Авторизация отменена (код %d)." % rc)
            else:
                self._message(
                    Gtk.MessageType.ERROR,
                    "Установщик завершился с кодом %d.\n\nВывод:\n%s"
                    % (rc, tail or "(пусто)"))
            return False

        def _message(self, mtype, text):
            dlg = Gtk.MessageDialog(transient_for=self, flags=0,
                                    message_type=mtype,
                                    buttons=Gtk.ButtonsType.CLOSE,
                                    text=text)
            dlg.run()
            dlg.destroy()

    win = ColorWindow()
    win.show_all()
    if os.environ.get("KCB_PRINT_GEOMETRY"):
        while Gtk.events_pending():
            Gtk.main_iteration()
        kids = ",".join(
            "%s=%d/%d" % (type(c).__name__, c.get_preferred_width()[0],
                          c.get_preferred_width()[1])
            for c in win.get_children())
        print("GEOMETRY width=%d height=%d header_lines=%d hint_lines=%d "
              "win_pref=%d/%d children=%s" % (
                  win.get_allocated_width(), win.get_allocated_height(),
                  win._header.get_layout().get_line_count(),
                  win._hint.get_layout().get_line_count(),
                  win.get_preferred_width()[0], win.get_preferred_width()[1],
                  kids))
        return 0
    Gtk.main()
    return 0


def _failure_report():
    """Сохранить трассировку и показать её без терминала (лог + диалог)."""
    import traceback
    text = traceback.format_exc()
    log_path = os.path.join(os.path.expanduser("~"), ".cache",
                            "kali-kit-colors", "last-error.log")
    try:
        os.makedirs(os.path.dirname(log_path), exist_ok=True)
        with open(log_path, "w", encoding="utf-8") as fh:
            fh.write(text)
    except OSError:
        log_path = "(лог записать не удалось)"
    shown = False
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        dlg = Gtk.MessageDialog(
            message_type=Gtk.MessageType.ERROR,
            buttons=Gtk.ButtonsType.CLOSE,
            text="Не удалось открыть «Цвет заставки Kali»")
        dlg.format_secondary_text(
            "Подробности: %s\n\n%s" % (log_path, text.strip()[-1500:]))
        dlg.run()
        dlg.destroy()
        shown = True
    except Exception:
        pass
    if not shown:
        for cmd in (
            ["zenity", "--error", "--title=Цвет заставки Kali",
             "--text=Не удалось открыть окно. Подробности: %s" % log_path],
            ["xmessage", "-center",
             "Цвет заставки Kali: не удалось открыть окно.\n"
             "Подробности: %s" % log_path],
        ):
            try:
                subprocess.run(cmd, timeout=15,
                              stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL)
                shown = True
                break
            except Exception:
                continue
    if not shown:
        sys.stderr.write(text)
    return 1


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--list" in argv:
        for slug, name in KIT_COLORS:
            print("%s=%s" % (slug, name))
        return 0
    if "--current" in argv:
        slug = current_color()
        print("color=%s" % slug)
        print("name=%s" % (color_name(slug) if slug else ""))
        return 0
    if "--apply" in argv:
        i = argv.index("--apply")
        if i + 1 >= len(argv):
            sys.stderr.write("usage: %s --apply <slug>\n" % sys.argv[0])
            return 2
        slug = argv[i + 1]
        if slug not in {s for s, _ in KIT_COLORS}:
            sys.stderr.write("неизвестный цвет: %s\n" % slug)
            return 2
        cmd = build_command(slug)
        if os.environ.get("KCB_ROOT"):
            print(" ".join(cmd))
            return 0
        return subprocess.call(cmd)
    if argv:
        sys.stderr.write(
            "usage: %s [--list|--current|--apply <slug>]\n" % sys.argv[0])
        return 2
    try:
        return run_gui()
    except Exception:
        return _failure_report()


if __name__ == "__main__":
    sys.exit(main())
