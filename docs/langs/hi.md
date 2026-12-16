# Kali Linux बूटलोडर

Kali Linux के लिए एकसमान पृष्ठभूमि और रंग किट: GRUB → Plymouth/LUKS → GDM → GNOME. एकबार की बूट एनिमेशन "दो चमक" (ठीक 3 सेकंड) पहली फ़्रेम से ही काले ड्रैगन को दिखाती है; दूसरी चमक सटीक वॉलपेपर पर ले जाती है. 15 रंग चुनने को; GRUB काल-सफ़ेद रहता है.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. संग्रह डाउनलोड करें और SHA-256 जाँचें:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. निकालें और इंस्टॉल स्क्रिप्ट चलाएँ:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. रंग चुनें (Enter = डिफ़ॉल्ट), फिर रीबूट करें।
