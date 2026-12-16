# Завантажувач Kali Linux

Єдиний набір фонів і кольорів для Kali Linux: GRUB → Plymouth/LUKS → GDM → GNOME. Разова анімація завантаження «Два спалахи» (рівно 3 с) показує чорного дракона з першого кадру; другий спалах виводить точні шпалери. 15 кольорів на вибір; GRUB лишається чорно-білим.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Завантажте архів і перевірте SHA-256:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Розпакуйте та запустіть скрипт встановлення:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Оберіть колір (Enter = типовий) і перезавантажтеся.
