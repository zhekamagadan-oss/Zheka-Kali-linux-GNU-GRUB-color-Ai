# Carregador de inicialização do Kali Linux

Um kit uniforme de plano de fundo e cores para Kali Linux: GRUB → Plymouth/LUKS → GDM → GNOME. A animação de inicialização única «Dois clarões» (exatamente 3 s) mostra o dragão preto já no primeiro quadro; o segundo clarão leva às imagens de fundo exatas. 15 cores para escolher; o GRUB continua em preto e branco.

*Languages: [English](../../README.en.md) · [Русский](../../README.ru.md)*

## Установка / Installation

1. Baixe o arquivo e verifique o SHA-256:

`https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz`

```
29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f
```

2. Descompacte e execute o script de instalação:

```zsh
curl -fL -o "$HOME/kali-boot-wallpaper-2.9.9.tar.gz' 'https://github.com/zhekamagadan-oss/Zheka-Kali-linux-GNU-GRUB-color-Ai/releases/download/v2.9.9/kali-boot-wallpaper-2.9.9.tar.gz' && echo "29b6affe8e7ff4caef77c37f63697838a76fbbdce4fdd31de5a8d8de96087b5f  $HOME/kali-boot-wallpaper-2.9.9.tar.gz" | sha256sum -c - && tar -xzf "$HOME/kali-boot-wallpaper-2.9.9.tar.gz" -C "$HOME" && cd "$HOME/kali-boot-wallpaper" && sudo ./Изменение-фона-загрузчика.sh
```

3. Escolha a cor (Enter = padrão) e reinicie.
