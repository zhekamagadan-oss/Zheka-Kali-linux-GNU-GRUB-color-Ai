# Kali Linux 부트로더

Kali Linux 통합 배경·색상 키트: GRUB → Plymouth/LUKS → GDM → GNOME. 일회성 부팅 애니메이션 «두 번의 섬광»(정확히 3초)은 첫 프레임부터 검은 용을 보여 주고, 두 번째 섬광에서 정확한 배경화면으로 넘어갑니다. 15가지 색상 선택; GRUB은 흑백을 유지합니다.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. 아카이브를 내려받고 SHA-256을 확인합니다:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. 압축을 풀고 설치 스크립트를 실행합니다:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. 색상을 선택하고(Enter = 기본값) 재부팅합니다.
