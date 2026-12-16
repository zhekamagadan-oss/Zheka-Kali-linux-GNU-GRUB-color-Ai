# Pemuat boot Kali Linux

Kit latar belakang dan warna yang seragam untuk Kali Linux: GRUB → Plymouth/LUKS → GDM → GNOME. Animasi boot sekali jalan „Dua kilatan“ (tepat 3 detik) menampilkan naga hitam sejak frame pertama; kilatan kedua membawa ke latar belakang yang persis. 15 warna bisa dipilih; GRUB tetap hitam-putih.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Unduh arsip dan periksa SHA-256:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Ekstrak dan jalankan skrip pemasangan:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Pilih warna (Enter = bawaan) lalu restart.
