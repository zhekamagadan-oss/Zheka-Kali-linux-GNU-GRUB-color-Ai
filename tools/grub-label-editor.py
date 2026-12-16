#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Редактор меню загрузчика — нативное приложение для смены надписей в GRUB.

Меняет строку GRUB_DISTRIBUTOR в /etc/default/grub и перегенерирует
/boot/grub/grub.cfg через update-grub. Именно из этой переменной
/etc/grub.d/10_linux собирает главную запись «<Название> GNU/Linux»
и подменю «Advanced options for <Название> GNU/Linux».

Режимы:
  (без аргументов)   графическое окно GTK3 (нужны python3-gi, gir1.2-gtk-3.0)
  --current          показать текущее значение и надписи из grub.cfg
  --predict TEXT     показать, каким будет главное название меню
  --apply TEXT       записать значение и выполнить update-grub (для pkexec/тестов)

Для безroot-тестов: переменная окружения KALI_GRUB_ROOT добавляет префикс
ко всем путям (/etc/default/grub, /boot/grub/grub.cfg) и отключает update-grub.
"""

import os
import re
import shlex
import shutil
import subprocess
import sys

APP_TITLE = "Редактор меню загрузчика"
DEFAULT_DISTRIBUTOR_TEMPLATE = (
    "GRUB_DISTRIBUTOR=`( . /etc/os-release && echo ${NAME} )`"
)
MAX_TITLE_LEN = 100


# ---------------------------------------------------------------- пути/корень
def root_prefix():
    # Боевой запуск (без KALI_GRUB_ROOT) обязан давать абсолютные пути:
    # os.path.join("", "boot/...") дал бы относительный путь, и редактор
    # искал бы /etc/default/grub и grub.cfg в рабочей папке (2.9.1).
    return os.environ.get("KALI_GRUB_ROOT") or "/"


def path_grub_default():
    return os.path.join(root_prefix(), "etc/default/grub")


def path_os_release():
    return os.path.join(root_prefix(), "etc/os-release")


def path_grub_cfg():
    return os.path.join(root_prefix(), "boot/grub/grub.cfg")


# ------------------------------------------- системный комплект и цвет
KIT_SYS_DIR_NAME = "kali-custom-wallpaper-kit"
KIT_COLORS = (
    ("red", "красный"), ("orange", "оранжевый"), ("yellow", "жёлтый"),
    ("green", "зелёный"), ("emerald", "изумрудный"), ("cyan", "голубой"),
    ("blue", "синий"), ("violet", "фиолетовый"), ("white", "белый"),
    ("lime", "салатовый"), ("amber", "янтарный"), ("teal", "бирюзовый"),
    ("indigo", "индиго"), ("magenta", "пурпурный"), ("pink", "розовый"),
)


def path_kit_dir():
    return os.path.join(root_prefix(), "usr/local/share", KIT_SYS_DIR_NAME)


def path_state():
    return os.path.join(root_prefix(), "var/lib/kali-custom-wallpaper/state.conf")


def kit_installer_path():
    return os.path.join(path_kit_dir(), "Изменение-фона-загрузчика.sh")


def kit_installer():
    p = kit_installer_path()
    return p if os.path.isfile(p) and os.access(p, os.R_OK) else None


def current_color():
    text = _read_file(path_state()) or ""
    m = re.search(r"^KIT_COLOR=(\S+)", text, re.M)
    if m and m.group(1) in {slug for slug, _ in KIT_COLORS}:
        return m.group(1)
    return ""


def color_name(slug):
    for s, n in KIT_COLORS:
        if s == slug:
            return n
    return slug


def find_update_grub():
    for c in ("/usr/sbin/update-grub", "/usr/local/sbin/update-grub",
              "/sbin/update-grub"):
        if os.path.exists(c):
            return c
    return shutil.which("update-grub") or shutil.which("grub-mkconfig")


# ------------------------------------------------------- логика 10_linux
def predict_os(distributor):
    """Точная копия case-логики /etc/grub.d/10_linux (grub2.14)."""
    d = (distributor or "").strip()
    if not d:
        return "GNU/Linux"
    if d == "Ubuntu" or d.endswith("GNU/Linux"):
        return d
    return d + " GNU/Linux"


def predict_titles(distributor):
    os_name = predict_os(distributor)
    return {
        "main": os_name,
        "submenu": "Advanced options for " + os_name,
        "versioned": os_name + ", with Linux <версия ядра>",
    }


# ------------------------------------------------------------ чтение conf
def _read_file(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return None


def _active_distributor_line(text):
    for idx, line in enumerate(text.splitlines()):
        if re.match(r"^\s*GRUB_DISTRIBUTOR\s*=", line):
            return idx, line
    return None, None


def _value_from_line(line):
    raw = line.split("=", 1)[1].strip()
    if not raw:
        return ""
    if "os-release" in raw and raw.startswith("`"):
        # Шаблон дистрибутива: читаем NAME из os-release.
        osr = _read_file(path_os_release())
        if osr:
            for l in osr.splitlines():
                m = re.match(r'^NAME="?([^"\n]+)"?$', l.strip())
                if m:
                    return m.group(1)
        return ""
    try:
        parts = shlex.split(raw, posix=True)
        return parts[0] if parts else ""
    except ValueError:
        return raw.strip("\"'")


def current_distributor():
    """Текущее значение GRUB_DISTRIBUTOR ('' = не задано)."""
    text = _read_file(path_grub_default())
    if text is None:
        return ""
    _, line = _active_distributor_line(text)
    if line is None:
        return ""
    return _value_from_line(line)


# -------------------------------------------------------- запись conf
def shell_single_quote(value):
    return "'" + value.replace("'", "'\\''") + "'"


def validate_title(value):
    value = (value or "").strip()
    if "\n" in value or "\r" in value or "\x00" in value:
        raise ValueError("название не может содержать перевод строки")
    if len(value) > MAX_TITLE_LEN:
        raise ValueError("название слишком длинное (максимум %d символов)" % MAX_TITLE_LEN)
    return value


def apply_distributor(value, run_update=True):
    """Записать GRUB_DISTRIBUTOR в /etc/default/grub и обновить grub.cfg."""
    value = validate_title(value)
    path = path_grub_default()
    text = _read_file(path)
    if text is None:
        text = "# Создано редактором меню загрузчика\n" + DEFAULT_DISTRIBUTOR_TEMPLATE + "\n"

    # Первая активная строка заменяется, остовые дубли убираются.
    lines = text.splitlines()
    out = []
    replaced = False
    for line in lines:
        if re.match(r"^\s*GRUB_DISTRIBUTOR\s*=", line):
            if replaced:
                continue
            if value:
                out.append("GRUB_DISTRIBUTOR=" + shell_single_quote(value))
            else:
                out.append(DEFAULT_DISTRIBUTOR_TEMPLATE)  # вернуть как было
            replaced = True
        else:
            out.append(line)
    if not replaced:
        if not out or out[-1].strip():
            out.append("")
        out.append(
            "GRUB_DISTRIBUTOR=" + shell_single_quote(value)
            if value
            else DEFAULT_DISTRIBUTOR_TEMPLATE
        )

    # Резервная копия оригинала (первый раз).
    bak = path + ".bak-kali-label"
    if not os.path.exists(bak) and os.path.exists(path):
        shutil.copy2(path, bak)

    tmp = path + ".tmp-kali-label"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")
    os.replace(tmp, path)

    if run_update and not root_prefix():
        update = find_update_grub()
        if not update:
            raise RuntimeError("update-grub не найден")
        cmd = [update] if update.endswith("update-grub") else [update, "-o", path_grub_cfg()]
        env = os.environ.copy()
        env["PATH"] = "/usr/sbin:/usr/bin:/sbin:/bin:" + env.get("PATH", "")
        res = subprocess.run(cmd, capture_output=True, text=True, env=env)
        if res.returncode != 0:
            raise RuntimeError(
                "update-grub завершился с ошибкой: "
                + (res.stderr or res.stdout or "").strip()[:300]
            )
    return value


# ------------------------------------------------------- надписи из grub.cfg
def parse_menu_titles(cfg_text):
    titles = []
    if not cfg_text:
        return titles
    for line in cfg_text.splitlines():
        m = re.match(r"^\s*(menuentry|submenu)\s+'([^']*)'", line)
        if m:
            prefix = "▸ " if m.group(1) == "submenu" else ""
            titles.append(prefix + m.group(2))
    return titles


def current_menu_titles():
    return parse_menu_titles(_read_file(path_grub_cfg()) or "")


def parse_grub_menu():
    """(titles, distributor, raw_grub) для GUI-статуса.

    raw_grub: None — /etc/default/grub не прочитан; "" — не задан;
    иначе — сырое значение строки GRUB_DISTRIBUTOR (шаблон или имя).
    """
    titles = current_menu_titles()
    distributor = current_distributor()
    text = _read_file(path_grub_default())
    if text is None:
        return titles, distributor, None
    _, line = _active_distributor_line(text)
    if line is None:
        return titles, distributor, ""
    raw = line.split("=", 1)[1].strip()
    return titles, distributor, raw


# ============================================================ CLI
def cli_current():
    dist = current_distributor()
    print("distributor=" + dist)
    for key, val in predict_titles(dist).items():
        print("%s=%s" % (key, val))
    titles = current_menu_titles()
    if titles:
        for t in titles:
            print("menu=" + t)
    else:
        print("menu=(grub.cfg не найден или пуст)")
    return 0


def cli_predict(value):
    print(predict_os(value))
    return 0


def cli_apply(value):
    try:
        apply_distributor(value, run_update=not bool(root_prefix()))
    except (ValueError, RuntimeError) as exc:
        print("ОШИБКА: %s" % exc, file=sys.stderr)
        return 1
    print("OK: GRUB_DISTRIBUTOR обновлён; итоговое название: %s" % predict_os(value))
    return 0


# ============================================================ GUI (GTK3)
def gui_main():
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk, GLib
    except Exception as exc:
        sys.stderr.write("GTK3 недоступен (%s).\n" % exc)
        sys.stderr.write("Установите его командой: sudo apt install gir1.2-gtk-3.0\n")
        sys.stderr.write("Пока GTK недоступен, можно использовать командный режим:\n")
        sys.stderr.write("  kali-grub-label-editor --current|--predict|--apply\n")
        return 3
    import threading

    class EditorWindow(Gtk.Window):
        def __init__(self):
            super().__init__(title=APP_TITLE)
            self.set_icon_name("preferences-system")
            self.set_default_size(700, 660)
            self.set_border_width(12)
            self._busy = False
            self._build()
            self.refresh_all()

        # -------------------------------------------------- сборка
        def _build(self):
            outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)

            # 1) «Изменить загрузчик» — цвет комплекта
            cframe = Gtk.Frame(label="Изменить загрузчик")
            cbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            cbox.set_border_width(8)
            self.color_btn = Gtk.Button(label="Изменить загрузчик…")
            self.color_btn.get_style_context().add_class("suggested-action")
            self.color_btn.connect("clicked", self.on_color_dialog)
            cbox.pack_start(self.color_btn, False, False, 0)
            self.color_status = Gtk.Label(xalign=0)
            self.color_status.set_line_wrap(True)
            cbox.pack_start(self.color_status, True, True, 0)
            cframe.add(cbox)
            outer.pack_start(cframe, False, False, 0)

            # 2) журнал запуска (вывод установщика / pkexec)
            self.log_view = Gtk.TextView(editable=False, cursor_visible=False,
                                         monospace=True)
            self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
            log_scroll = Gtk.ScrolledWindow()
            log_scroll.set_policy(Gtk.PolicyType.AUTOMATIC,
                                  Gtk.PolicyType.AUTOMATIC)
            log_scroll.set_min_content_height(90)
            log_scroll.add(self.log_view)
            outer.pack_start(log_scroll, False, False, 0)

            # 3) надписи меню
            lframe = Gtk.Frame(label="Надписи меню загрузчика (GRUB)")
            vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
            vbox.set_border_width(8)

            lbl = Gtk.Label(xalign=0)
            lbl.set_text("Название (как оно выглядит в меню выбора ОС, без "
                         "кавычек и апострофов):")
            vbox.pack_start(lbl, False, False, 0)

            scroll = Gtk.ScrolledWindow()
            scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
            scroll.set_min_content_height(90)
            self.menu_view = Gtk.TextView()
            self.menu_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
            self.menu_view.set_monospace(True)
            scroll.add(self.menu_view)
            vbox.pack_start(scroll, True, True, 0)

            entry_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            self.entry = Gtk.Entry()
            self.entry.set_placeholder_text("Например: Мой Linux")
            self.entry.connect("changed", self.on_entry_changed)
            entry_box.pack_start(self.entry, True, True, 0)
            self.preview = Gtk.Label(xalign=0)
            self.preview.set_line_wrap(True)
            self.preview.set_max_width_chars(34)
            entry_box.pack_start(self.preview, False, False, 0)
            vbox.pack_start(entry_box, False, False, 0)

            btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            self.apply_btn = Gtk.Button(label="Применить")
            self.apply_btn.get_style_context().add_class("suggested-action")
            self.apply_btn.connect("clicked", self.on_apply)
            btn_box.pack_start(self.apply_btn, False, False, 0)
            refresh_btn = Gtk.Button(label="Обновить список")
            refresh_btn.connect("clicked", lambda _b: self.refresh_menu())
            btn_box.pack_start(refresh_btn, False, False, 0)
            self.cfg_btn = Gtk.Button(label="Создать grub.cfg")
            self.cfg_btn.connect("clicked", self.on_create_cfg)
            btn_box.pack_start(self.cfg_btn, False, False, 0)
            vbox.pack_start(btn_box, False, False, 0)

            hint = Gtk.Label(xalign=0)
            hint.set_line_wrap(True)
            hint.set_markup("<small>Название сохраняется в /etc/default/grub, "
                            "а меню обновляется автоматически через update-grub.</small>")
            vbox.pack_start(hint, False, False, 0)

            lframe.add(vbox)
            outer.pack_start(lframe, True, True, 0)

            # 4) статус файлов
            self.fs_status = Gtk.Label(xalign=0)
            self.fs_status.set_line_wrap(True)
            outer.pack_start(self.fs_status, False, False, 0)

            self.add(outer)

        # -------------------------------------------------- журнал
        def _append_log(self, text):
            buf = self.log_view.get_buffer()
            end = buf.get_end_iter()
            buf.insert(end, text + "\n")
            self.log_view.scroll_to_iter(buf.get_end_iter(), 0.0, False, 0.0, 0.0)

        def _log_clear(self):
            self.log_view.get_buffer().set_text("")

        # -------------------------------------------------- состояние
        def _refresh_color_status(self):
            slug = current_color()
            kit = kit_installer()
            if slug:
                text = "Сейчас: %s" % color_name(slug)
            elif not os.path.exists(path_state()):
                text = "state.conf отсутствует — комплект ещё не установлен"
            elif not os.access(path_state(), os.R_OK):
                text = "state.conf не прочитан: нет прав на чтение"
            else:
                text = "цвет не задан в state.conf"
            if not kit:
                text += "  ·  системный комплект не найден — установите архив заново"
            self.color_status.set_text(text)
            self.color_btn.set_sensitive(bool(kit) and not self._busy)

        def refresh_menu(self):
            try:
                titles, distributor, raw_grub = parse_grub_menu()
            except Exception as exc:
                self.menu_view.get_buffer().set_text("Ошибка чтения: %s" % exc)
                self.preview.set_text("")
                return
            if not titles:
                cfg = path_grub_cfg()
                if os.path.exists(cfg):
                    msg = ("grub.cfg найден, но в нём нет записей "
                           "многосистемного меню (записи Windows, других "
                           "установленных систем). Название изменит только "
                           "меню Linux — пункт Linux в меню сохранится.")
                else:
                    msg = ("grub.cfg не найден: %s\n"
                           "Нажмите «Создать grub.cfg» — файл соберётся "
                           "штатным update-grub, затем список появится."
                           % cfg)
                self.menu_view.get_buffer().set_text(msg)
                self.preview.set_text("")
            else:
                self.menu_view.get_buffer().set_text("\n".join(titles))
                self.on_entry_changed(None)
            cfg = path_grub_cfg()
            if os.path.exists(cfg):
                cfg_text = "grub.cfg: найден (%d записей)" % len(titles)
                self.cfg_btn.set_visible(False)
            else:
                cfg_text = "grub.cfg: НЕТ — %s" % cfg
                self.cfg_btn.set_visible(True)
            if raw_grub is not None:
                dist_text = ("GRUB_DISTRIBUTOR=%s" % raw_grub) if raw_grub else \
                            "GRUB_DISTRIBUTOR не задан в /etc/default/grub"
            else:
                dist_text = "/etc/default/grub не прочитан"
            self.fs_status.set_markup("<small>%s · %s</small>"
                                      % (GLib.markup_escape_text(cfg_text),
                                         GLib.markup_escape_text(dist_text)))

        def refresh_all(self):
            self.refresh_menu()
            self._refresh_color_status()

        def on_entry_changed(self, _entry):
            value = self.entry.get_text().strip()
            if not value:
                self.preview.set_text("")
                self.apply_btn.set_sensitive(False)
                return
            try:
                predicted = predict_os(value)
            except Exception as exc:
                predicted = ""
                sys.stderr.write("prediction error: %s\n" % exc)
            self.preview.set_text('Будет: "%s"' % predicted)
            self.apply_btn.set_sensitive(True)

        # -------------------------------------------------- общий запуск
        def _begin(self, label, cmd):
            if self._busy:
                return False
            self._busy = True
            self._log_clear()
            self._append_log("$ " + label)
            self.color_btn.set_sensitive(False)
            self.apply_btn.set_sensitive(False)
            self.cfg_btn.set_sensitive(False)

        def _end(self):
            self._busy = False
            self.apply_btn.set_sensitive(True)
            self._refresh_color_status()
            try:
                self.cfg_btn.set_visible(
                    not os.path.exists(path_grub_cfg()))
            except Exception:
                pass

        def _run_bg(self, cmd, done_cb):
            def worker():
                try:
                    proc = subprocess.Popen(
                        cmd, stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, text=True, bufsize=1)
                except FileNotFoundError as exc:
                    GLib.idle_add(done_cb, 127, "не найдено: %s" % exc)
                    return
                tail = []
                for line in proc.stdout:
                    line = line.rstrip("\n")
                    GLib.idle_add(self._append_log, line)
                    tail.append(line)
                    if len(tail) > 15:
                        tail.pop(0)
                rc = proc.wait()
                GLib.idle_add(done_cb, rc, "\n".join(tail))
            threading.Thread(target=worker, daemon=True).start()

        def _error(self, text):
            d = Gtk.MessageDialog(transient_for=self, flags=0,
                                  message_type=Gtk.MessageType.ERROR,
                                  buttons=Gtk.ButtonsType.CLOSE,
                                  text="Не применено")
            d.format_secondary_text(text)
            d.run()
            d.destroy()

        def _info(self, text):
            d = Gtk.MessageDialog(transient_for=self, flags=0,
                                  message_type=Gtk.MessageType.INFO,
                                  buttons=Gtk.ButtonsType.CLOSE,
                                  text="Готово")
            d.format_secondary_text(text)
            d.run()
            d.destroy()

        # -------------------------------------------------- цвет
        def on_color_dialog(self, _btn):
            if self._busy:
                return
            kit = kit_installer()
            if not kit:
                self._error("Системный комплект не найден:\n%s\n\n"
                            "Установите комплект заново из архива новой "
                            "версии — и приложение снова сможет менять цвет."
                            % kit_installer_path())
                return
            dlg = Gtk.Dialog(title="Изменить загрузчик", transient_for=self,
                             flags=0)
            dlg.add_buttons("Отмена", Gtk.ResponseType.CANCEL,
                            "Применить", Gtk.ResponseType.OK)
            dlg.set_default_response(Gtk.ResponseType.OK)
            area = dlg.get_content_area()
            area.set_spacing(8)
            area.set_border_width(10)
            lbl = Gtk.Label(xalign=0)
            lbl.set_text("Цвет комплекта (заставка, вход, рабочий стол):")
            combo = Gtk.ComboBoxText()
            for slug, name in KIT_COLORS:
                combo.append(slug, name)
            current = current_color() or "emerald"
            combo.set_active_id(current)
            hint = Gtk.Label(xalign=0)
            hint.set_line_wrap(True)
            hint.set_markup("<small>Займёт несколько минут (пересборка "
                            "initramfs) и потребует пароль root. GRUB остаётся "
                            "чёрно-белым — цвет появится с заставки "
                            "и на входе.</small>")
            area.add(lbl)
            area.add(combo)
            area.add(hint)
            dlg.show_all()
            resp = dlg.run()
            slug = combo.get_active_id()
            dlg.destroy()
            if resp != Gtk.ResponseType.OK or not slug:
                return
            self._begin("%s --color %s" % (kit, slug),
                        ["pkexec", kit, "--color", slug])
            self._run_bg(["pkexec", kit, "--color", slug],
                         self._color_done)

        def _color_done(self, rc, tail):
            self._end()
            if rc == 0:
                self._info("Цвет применён: %s.\n\nПерезагрузитесь — "
                           "новый цвет появится на заставке, входе и рабочем "
                           "столе." % color_name(current_color() or "?"))
            elif rc in (126, 127):
                self._error("Авторизация отменена (код %d)." % rc)
            else:
                self._error("Установщик завершился с кодом %d.\n\nВывод:\n%s"
                            % (rc, tail or "(пусто)"))
            self.refresh_all()

        # -------------------------------------------------- надписи
        def on_apply(self, _btn):
            if self._busy:
                return
            value = self.entry.get_text().strip()
            if not value:
                self._error("Введите название меню.")
                return
            cmd = ["pkexec", sys.executable, os.path.abspath(__file__),
                   "--apply", value]
            if not self._begin(" ".join(cmd[:2] + ["…", "--apply", value]),
                               cmd):
                return
            self._run_bg(cmd, self._apply_done)

        def _apply_done(self, rc, tail):
            self._end()
            if rc == 0:
                self._info("Название применено и меню загрузчика обновлено.")
            elif rc in (126, 127):
                self._error("Авторизация отменена (код %d)." % rc)
            else:
                self._error("Действие завершилось с кодом %d.\n\nВывод:\n%s"
                            % (rc, tail or "(пусто)"))
            self.refresh_all()

        def on_create_cfg(self, _btn):
            if self._busy:
                return
            update = find_update_grub()
            if not update:
                self._error("update-grub не найден в системе.")
                return
            cmd = ["pkexec", update]
            if not self._begin("pkexec %s" % update, cmd):
                return
            self._run_bg(cmd, self._cfg_done)

        def _cfg_done(self, rc, tail):
            self._end()
            if rc == 0:
                self._info("grub.cfg создан. Список меню обновлён.")
            elif rc in (126, 127):
                self._error("Авторизация отменена (код %d)." % rc)
            else:
                self._error("update-grub завершился с кодом %d.\n\nВывод:\n%s"
                            % (rc, tail or "(пусто)"))
            self.refresh_all()

    win = EditorWindow()
    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    win.refresh_all()
    Gtk.main()
    return 0


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--apply" in argv:
        i = argv.index("--apply")
        if i + 1 >= len(argv):
            sys.stderr.write("usage: %s --apply <новое название>\n" % sys.argv[0])
            return 2
        return cli_apply(argv[i + 1])
    if "--predict" in argv:
        i = argv.index("--predict")
        if i + 1 >= len(argv):
            sys.stderr.write("usage: %s --predict <название>\n" % sys.argv[0])
            return 2
        try:
            return cli_predict(argv[i + 1])
        except ValueError as exc:
            sys.stderr.write("%s\n" % exc)
            return 2
    if "--current" in argv:
        return cli_current()
    if argv:
        sys.stderr.write("unknown arguments: %s\n" % " ".join(argv))
        return 2
    return gui_main()


if __name__ == "__main__":
    sys.exit(main())
