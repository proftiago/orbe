# Orbe · Fast OS — guia para o Claude (sessões na nuvem)

Este repositório é o **backup da configuração do desktop do Tiago** (CachyOS + Hyprland 0.56 com
configuração em Lua + Quickshell). Fale com ele em **português**.

## O que é cada pasta
- `home/` espelha a home do PC (`home/.config/quickshell` = `~/.config/quickshell`, etc.).
  **Edite sempre dentro de `home/`.** O script `orbe-nuvem` do PC copia daqui para o sistema.
- `home/.config/quickshell/` — o shell (barra "ilha", painéis, apps do Orbe em QML).
  `services/` são singletons; `shell.qml` monta tudo.
- `home/.config/hypr/` — Hyprland (`hyprland.lua` + `modules/*.lua`) e `scripts/` (Python/Bash do Orbe).
- `install.sh`, `packages/`, `system/` — instalação em máquina nova (só Arch). Não mexa sem pedido.

## Como trabalhar aqui (sessão na nuvem)
- Você **não** tem o PC: não dá para rodar o Quickshell, o Hyprland, tirar prints nem ver arquivos
  pessoais. Faça mudanças pequenas, revise com cuidado e explique o que não pôde testar.
- Trabalhe num **ramo próprio** (`claude/...` ou `nuvem`) e faça push dele. **Nunca** faça push direto no `main`.
  Quando o PC ligar, o `orbe-nuvem` pergunta ao Tiago se aplica o ramo, junta no `main` e apaga o ramo.
- Não altere arquivos gerados: `home/.config/hypr/modules/style.lua`, `colors.lua`, `settings.lua`,
  `home/.config/kitty/colors.conf`, `home/.config/gtk-*/gtk.css`, `home/.local/state/**`.
- Nunca coloque segredos no repositório (links de agenda, sessões, senhas).

## Convenções do código
- Textos da interface em português dentro de `I18n.t("...")`; a tradução inglesa vai em
  `home/.config/quickshell/services/strings-en.json`. Comentários em português.
- Cores sempre de `ShellState` (bg, s0–s5, fg, fgSoft, textDim, textFaint, accent, panel…), nunca cores fixas.
- Textos cinzas secundários: `ShellState.textDim` / `ShellState.textFaint`. Nada de cinzas fixos ("#1c1c1e"…):
  use `ShellState.s0`–`s5` (cores fixas só quando são de propósito: canetas, categorias, sobreposição em fotos).
- Busca nos apps: `common/SearchBar.qml` aberto por `Ctrl+F`, e o `Esc` fecha a busca antes de fechar o app.
- Abrir apps: `ShellState.launch(cmd, cwd)`.
- **Nunca** escreva caminhos da home no código: scripts do Orbe = `Paths.lib` (QML) ou a pasta do próprio script;
  logo/sons/Conversas = `Paths.data`; arquivos do shell = `Quickshell.shellPath("…")`; no Lua, `ORBE_LIB`.
  Chamadas `qs ipc` sem `-c` (o `QS_CONFIG_PATH` diz qual shell). Isso permite instalar o Orbe por pacote (`pkg/`).
- Tipo QML novo numa pasta com `qmldir` precisa de uma linha no `qmldir` (e o shell precisa reiniciar no PC).
  Singleton novo também entra em `_services` no `shell.qml`.
- O JavaScript do Qt não tem `Array.flatMap`. Ids não podem ter nome de global do JS (ex.: `gc`).
- Apps do Orbe (janelas `FloatingWindow`) abrem lado a lado como apps normais: layouts precisam
  funcionar em janelas pequenas.
- Hyprland usa **Lua** (`hl.config`, `hl.bind`, `hl.window_rule`, `hl.dsp.*`), não o formato antigo `.conf`.
  Teclado ABNT2: atalhos com Shift em pontuação usam o símbolo com Shift (ex.: `less`).
