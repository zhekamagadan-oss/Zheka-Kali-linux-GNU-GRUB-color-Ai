# Регрессионные тесты v2.9.2

Автономные harness'ы, которыми проверялись анимация Plymouth, превью и путь обновления с выпущенного архива v2.0.0. Обычному пользователю эти тесты запускать не нужно — они не входят в установку.

## Общие предпосылки

- Извлечённый корень пакета Plymouth из Kali: `/tmp/plymouth-run/root` (переопределяется `KCB_PLYMOUTH_ROOT`).
- `Xvfb`, `gcc`, `python3`, `python3-numpy`; для превью дополнительно `python3-pil`.
- Сетка `:99`; тесты сами поднимают и гасят Xvfb и `plymouthd`.
- `tests/fast_x11.py` — быстрый захват `XGetImage`; ImageMagick `import` слишком медленный для 3-секундного интро.

## Тесты

```bash
# Разовая интро-анимация «Две вспышки» (3 с): чёрный дракон виден с первого
# кадра, свечение из-под него, две вспышки с откатом в темноту (вторая ярче
# первой), финал = точное фоновое изображение (сравнение с background.png),
# поле пароля ждёт финала (гейтинг), полная статика хвоста (ptp=0), ввод и quit.
bash tests/test-plymouth-animation.sh

# GIF разового интро: preview/plymouth-animation.gif
# (600×480, 48 реальных кадров ~4–5 с, ≈100 мс/кадр, общая палитра) + лист фаз в $KCB_PM.
bash tests/capture-plymouth-gif.sh

# Пике-кадр финального кадра интро при 1920×1080 → assets/plymouth/preview.png (640×360)
# и preview/plymouth-preview.jpg (1280×720). После запуска обновите
# assets/plymouth/SHA256SUMS (см. tools/build_plymouth_animation.py --check).
bash tests/capture-plymouth-preview.sh

# Установленный v2.0.0 → Изменение-фона-загрузчика.sh текущей версии →
# повторная установка → цветовой флоу (--color, ввод «7» с клавиатуры,
# возврат на изумрудный) → SHA256-preflight на повреждённом ресурсе
# (dragon-00 и цветовой вариант) → полный откат.
# Требует неизменённый kali-boot-wallpaper-2.0.0.tar.gz (KCB_V2_ARCHIVE).
bash tests/test-upgrade-v20-v21.sh

# Редактор меню загрузчика: предсказание названий, запись GRUB_DISTRIBUTOR
# с шелл-экранированием, идемпотентность, .desktop и интеграция в установщик;
# кнопка «Изменить загрузчик» (2.8.0), системный мини-комплект, откат
# и абсолютные пути редактора без KALI_GRUB_ROOT (2.9.1); приложение
# «Цвет заставки Kali»: --list/--current/--apply, .desktop, установка
# и откат (2.9.6); GUI-дымовой тест окна под Xvfb, KCB_GTK_ROOT для CI
# без системного gi (2.9.7); геометрия окна: <=360 px, подсказка 2-3 строки,
# сжимаемость min<natural (2.9.9).
bash tests/test-grub-label-editor.sh
```

## Связанные проверки генератора

```bash
python3 tools/build_plymouth_animation.py --check   # 26 PNG + SHA256SUMS (синий)
python3 tools/build_plymouth_animation.py           # пересборка и обновление manifest
```
