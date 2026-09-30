# Orbe · Fast OS

Backup e instalador do meu sistema: CachyOS + Hyprland (config em Lua) +
Quickshell, com a ilha no topo como centro de tudo.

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
