# Kali Linux Bootloader — background & color kit

**Uniform Kali background: GRUB → Plymouth/LUKS → GDM → GNOME.**

*A one-time boot splash animation «Two Flashes» (exactly 3 s): the black dragon is visible from the very first frame, glow comes from **under** the dragon; the first flash lights **half** of the scene and rolls back into darkness, the second flash is full and transforms the screen into the **exact** desktop wallpaper (verified pixel by pixel). 15 colors for the splash, login screens and desktop. GRUB stays black-and-white by design.*

> Also known as: **Kali Linux GRUB color**, Kali Linux загрузчик, Kali Linux bootloader.

![Plymouth preview](preview/plymouth-preview.jpg)

## Installation

**Current release: v2.9.9** — [download the archive](https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz) · also see [GitHub Releases](../../releases/latest)

SHA-256:

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

1. Download the archive and verify the checksum:

```sh
sha256sum kali-boot-wallpaper-2.9.9.tar.gz   # must print the hash above
```

2. Extract and run the installer (choose a color, press **Enter** for the default):

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Wait for **«Готово (версия 2.9.9)»** and reboot: `sudo reboot`.

Full manual (Russian): [`ИНСТРУКЦИЯ.txt`](ИНСТРУКЦИЯ.txt) · [README.ru.md](README.ru.md)

## What's inside

- **GRUB** — black background, white dragon, white menu items (aspect 16:9 / 16:10 / 4:3).
- **Plymouth** — one-time 3-second animation, LUKS password screen, static exit frame = your wallpaper.
- **GDM / GNOME** — login screens and desktop with the same dragon.
- **«Цвет заставки Kali»** — native GTK app in the app menu: switch between 15 colors in one click (no terminal).
- Uninstallers, integrity checks, negative tests and a full test suite in `tests/`.

## Name in other languages

| Language | Name |
|---|---|
| English | Kali Linux Bootloader |
| Русский | Kali Linux загрузчик |
| Deutsch | Kali Linux-Bootloader |
| Español | Cargador de arranque de Kali Linux |
| Français | Chargeur d'amorçage Kali Linux |
| Português | Carregador de inicialização do Kali Linux |
| Italiano | Bootloader di Kali Linux |
| Polski | Bootloader Kali Linux |
| Türkçe | Kali Linux önyükleyici |
| العربية | محمّل إقلاع Kali Linux |
| 中文 | Kali Linux 引导加载程序 |
| 日本語 | Kali Linux ブートローダ |
| 한국어 | Kali Linux 부트로더 |
| हिन्दी | Kali Linux बूटलोडर |
| Bahasa Indonesia | Pemuat boot Kali Linux |
| Українська | Завантажувач Kali Linux |

## Translations

[Русский](README.ru.md) · [Deutsch](docs/langs/de.md) · [Español](docs/langs/es.md) · [Français](docs/langs/fr.md) · [Português](docs/langs/pt.md) · [Italiano](docs/langs/it.md) · [Polski](docs/langs/pl.md) · [Türkçe](docs/langs/tr.md) · [العربية](docs/langs/ar.md) · [中文](docs/langs/zh.md) · [日本語](docs/langs/ja.md) · [한국어](docs/langs/ko.md) · [हिन्दी](docs/langs/hi.md) · [Bahasa Indonesia](docs/langs/id.md) · [Українська](docs/langs/uk.md)
