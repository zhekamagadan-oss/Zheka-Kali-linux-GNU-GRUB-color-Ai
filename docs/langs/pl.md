# Bootloader Kali Linux

Jednolity zestaw tła i kolorów dla Kali Linux: GRUB → Plymouth/LUKS → GDM → GNOME. Jednorazowa animacja startowa „Dwa błyski” (dokładnie 3 s) pokazuje czarnego smoka od pierwszej klatki; drugi błysk przechodzi w dokładne tła. 15 kolorów do wyboru; GRUB pozostaje czarno-biały.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Pobierz archiwum i zweryfikuj SHA-256:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Rozpakuj i uruchom skrypt instalacyjny:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Wybierz kolor (Enter = domyślny) i zrestartuj.
