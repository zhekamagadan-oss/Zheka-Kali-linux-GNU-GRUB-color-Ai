# Kali Linux загрузчик — фон и цвет комплекта

**Единый фон Kali: GRUB → Plymouth/LUKS → GDM → GNOME.**

Разовая анимация заставки «Две вспышки» (ровно 3 с): чёрный дракон виден с первого кадра, свечение идёт из-под дракона; первая вспышка освещает **половину** сцены и откатывается в темноту, вторая вспышка полная и сразу даёт **точные** обои рабочего стола (проверяется попиксельно). 15 цветов на выбор для заставки, экранов входа и рабочего стола. GRUB по замыслу остаётся чёрно-белым.

*Также ищется как: Kali Linux GRUB color, Kali Linux bootloader.*

![Plymouth](preview/plymouth-preview.jpg)

## Установка

**Текущий релиз: v2.9.9** — [скачать архив](https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz) · также [GitHub Releases](../../releases/latest)

SHA-256:

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

1. Скачайте архив и проверьте контрольную сумму:

```sh
sha256sum kali-boot-wallpaper-2.9.9.tar.gz   # должен совпасть с хэшем выше
```

2. Распакуйте и запустите установщик (выберите цвет, **Enter** = цвет по умолчанию):

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Дождитесь **«Готово (версия 2.9.9)»** и перезагрузитесь: `sudo reboot`.

Полная инструкция: [`ИНСТРУКЦИЯ.txt`](ИНСТРУКЦИЯ.txt) · подробное описание и история версий: [README.md](README.md)

## Состав комплекта

- **GRUB** — чёрный фон, белый дракон, белые пункты меню.
- **Plymouth** — разовая анимация 3 с, экран пароля LUKS, статичный финальный кадр = ваши обои.
- **GDM / GNOME** — экраны входа и рабочий стол с тем же драконом.
- **«Цвет заставки Kali»** — нативное GTK-приложение в главном меню: смена одного из 15 цветов в один клик.
- Откат, проверки целостности и полный набор тестов в `tests/`.

## Языки

English · [Deutsch](docs/langs/de.md) · [Español](docs/langs/es.md) · [Français](docs/langs/fr.md) · [Português](docs/langs/pt.md) · [Italiano](docs/langs/it.md) · [Polski](docs/langs/pl.md) · [Türkçe](docs/langs/tr.md) · [العربية](docs/langs/ar.md) · [中文](docs/langs/zh.md) · [日本語](docs/langs/ja.md) · [한국어](docs/langs/ko.md) · [हिन्दी](docs/langs/hi.md) · [Bahasa Indonesia](docs/langs/id.md) · [Українська](docs/langs/uk.md)
