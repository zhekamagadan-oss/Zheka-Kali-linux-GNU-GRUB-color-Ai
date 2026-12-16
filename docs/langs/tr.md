# Kali Linux önyükleyici

Kali Linux için birleşik arka plan ve renk kiti: GRUB → Plymouth/LUKS → GDM → GNOME. Tek seferlik açılış animasyonu „İki parlaması“ (tam 3 s) siyah ejderhayı ilk kareden gösterir; ikinci parlama tam arka planlara geçer. 15 renk seçilebilir; GRUB siyah-beyaz kalır.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Arşivi indirin ve SHA-256'yı doğrulayın:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Çıkartın ve kurulum betiğini çalıştırın:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Rengi seçin (Enter = varsayılan) ve yeniden başlatın.
