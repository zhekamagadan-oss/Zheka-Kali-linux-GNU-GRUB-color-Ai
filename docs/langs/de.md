# Kali Linux-Bootloader

Ein einheitliches Farb- und Hintergrund-Kit für Kali Linux: GRUB → Plymouth/LUKS → GDM → GNOME. Die einmalige Startanimation „Zwei Blitze“ (genau 3 s) zeigt den schwarzen Drachen ab dem ersten Bild, die erste Blitz-Hälfte beleuchtet die halbe Szene, der zweite Blitz geht in die exakten Hintergrundbilder über. 15 Farben wählbar; GRUB bleibt schwarz-weiß.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Archiv herunterladen und SHA-256 prüfen:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Entpacken und Installations-Skript starten:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Farbe wählen (Enter = Standard) und danach neu starten.
