# Orbe · Fast OS

Backup e instalador do meu sistema: CachyOS + Hyprland (config em Lua) +
Quickshell, com a ilha no topo como centro de tudo.

![Área de trabalho](screenshots/desktop.png)

## Telas

| | |
|---|---|
| ![Tela de bloqueio](screenshots/lock-screen.png) | ![Busca](screenshots/launcher.png) |
| **Tela de bloqueio** · relógio, clima, agenda, música e desbloqueio pelo rosto | **Busca** · apps, arquivos e configurações num lugar só |
| ![Menu rápido](screenshots/quick-settings.png) | ![Música](screenshots/media.png) |
| **Menu rápido** · Wi-Fi, Bluetooth, energia, Não perturbe e notificações | **Música** · player na ilha com a capa ao fundo |
| ![Estilo e cores](screenshots/style.png) | ![Monitor do sistema](screenshots/system-monitor.png) |
| **Estilo e cores** · wallpapers, estilos da ilha e cores tiradas do wallpaper | **Monitor do sistema** · CPU, memória, temperatura e apps que mais gastam |
| ![Arquivos](screenshots/files.png) | ![Atalhos](screenshots/shortcuts.png) |
| **Arquivos** · colunas, etiquetas coloridas e Google Drive | **Atalhos** · lista com busca (Super + K) |
| ![Configurações](screenshots/settings.png) | ![Sobre](screenshots/about.png) |
| **Configurações** · tudo do Hyprland sem editar arquivos | **Sobre** · o Orbe e este computador |

## Apps do Orbe

Feitos para o sistema, com o mesmo visual (preto, cantos redondos, cor de destaque).

| App | Atalho | O que faz |
|---|---|---|
| **Arquivos** | Super + E | Colunas, galeria e lista; etiquetas coloridas; Google Drive; cofre; visualização rápida (espaço) |
| **Configurações** | ilha › menu rápido | Aparência, fontes, teclado, monitores, apps, armazenamento e backup no Drive, idioma, data, atalhos, tempo de uso, câmera, privacidade, textos rápidos, diagnóstico |
| **Notas** | Super + N | Editor ao vivo (Markdown), checklists, pastas, etiquetas, links entre notas, corretor, ditado por voz, modelos, nota do dia, histórico, PDF, notas no cofre |
| **Atalhos** | Super + K | Todos os atalhos do sistema, com busca |
| **Editor de captura** | miniatura da captura › lápis | Seta, caneta, retângulo, texto e borrão |
| **Cofre** | Arquivos › Cofre | Pasta criptografada (~/Cofre) que abre com o rosto ou a senha |
| **Boas-vindas** | primeiro login | Idioma, Wi-Fi, rosto, Google Drive e aparência num computador novo |
| **Web apps** | busca › colar um site | Qualquer site vira app (ex.: YouTube Music) |

### Na ilha

| Painel | Atalho |
|---|---|
| Busca (apps, arquivos, contas, câmbio, lembretes, `:textos`) | Super + Espaço |
| Menu rápido e notificações | bolinha da direita |
| Calendário, agenda, clima, timer | clique na ilha |
| Player, letras e visualizador | bolinha da esquerda |
| Estilo, wallpapers e cores | clique direito na ilha |
| Área de transferência | Super + Shift + V |
| Emojis | Super + . |
| Monitor do sistema (e bateria por app) | Ctrl + Shift + Esc |
| Trocar de janela | Alt + Tab |
| Nota rápida | Super + Shift + N |
| Copiar texto da tela (OCR) | Super + Shift + T |
| Caneta na tela / lupa | Super + D / Super + Z |
| Duplicar ou estender o monitor externo | Super + Shift + P |

### Por trás

Modo foco e pomodoro, modo jogo, modo compartilhar tela (esconde o que é
pessoal no Meet), lembretes, aula da agenda na ilha, microfone sem ruído,
ajustes da webcam, registro de câmera/microfone, bloqueio por proximidade,
backup dos arquivos no Drive, Downloads organizados, Orbe Doctor (checa e
conserta), ilha que se reabre sozinha, sons do Orbe, tema do navegador Zen.

## Restaurar num computador novo

```sh
git clone https://github.com/proftiago/orbe ~/Orbe
~/Orbe/install.sh
```

O `install.sh` pergunta antes de cada parte de sistema.

## O que tem aqui

| Pasta | Conteúdo |
|---|---|
| `home/.config/quickshell` | A ilha, menus, tela de bloqueio, Configurações, Arquivos… |
| `home/.config/hypr` | Hyprland (módulos em Lua), scripts do Orbe, tela de login (`greeter/`) e ajustes de sistema (`system/`) |
| `home/.config/{kitty,matugen,qt6ct,fastfetch,gtk-*}` | Terminal e temas gerados pela cor de destaque |
| `home/.local/share` | Logo do Orbe, fontes, cursor, web apps |
| `home/.local/state/quickshell` | Preferências (cor, botões do menu rápido, foco…) |
| `packages/` | Pacotes instalados (oficiais e AUR) |
| `system/` | Cópia das mudanças em `/etc`, só para referência |

## Fora do backup, de propósito

- o link secreto da agenda (`~/.config/orbe/config.json` vai sem ele)
- o rosto cadastrado no Howdy
- wallpapers baixados, caches e senhas

## Atualização automática

`orbe-backup.timer` roda `~/.config/hypr/scripts/orbe-backup` todo dia: copia
o que mudou, cria um commit e envia para cá.
