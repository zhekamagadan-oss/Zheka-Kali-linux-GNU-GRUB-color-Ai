# Chargeur d'amorçage Kali Linux

Un kit unifié de fond et de couleurs pour Kali Linux : GRUB → Plymouth/LUKS → GDM → GNOME. L'animation de démarrage unique « Deux éclairs » (exactement 3 s) montre le dragon noir dès la première image ; le second éclair amène aux arrière-plans exacts. 15 couleurs au choix ; GRUB reste en noir et blanc.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Téléchargez l'archive et vérifiez le SHA-256 :

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Décompressez et lancez le script d'installation :

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Choisissez la couleur (Enter = défaut) puis redémarrez.
