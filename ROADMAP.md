# Orbe — plano de evolução (outubro 2026)

Objetivo: transformar o Orbe de "uma configuração muito boa em cima do CachyOS" num
**sistema operacional próprio, baseado em Arch puro**, que instala, atualiza e se
conserta como um todo. Um caminho só de interface (a ilha do Orbe; o estilo Mac foi retirado).

## Onde estamos (levantamento de 06/10/2026)

- Base: **CachyOS** (Arch com pacotes recompilados para x86-64-v3 e kernel próprio).
  1.316 pacotes, ~950 vindos dos repositórios do CachyOS. Hyprland e Quickshell também são builds do CachyOS.
- Pacotes só do CachyOS: `linux-cachyos(-lts)`, `cachyos-settings`, `cachyos-hooks`, `cachyos-*-config` (fish/zsh),
  `cachyos-plymouth-*`, `cachyos-ananicy-rules` + `ananicy-cpp`, `chwd`, `scx-*`, `cachy-update`,
  `cachyos-kernel-manager`, `cachyos-rate-mirrors`, mirrorlists e keyring.
- Boot: Limine + mkinitcpio + Plymouth. Restauração: Timeshift (12 pontos). Backup: GitHub + Drive.
- Orbe hoje: ~32 mil linhas de QML em 140 arquivos + ~60 scripts; tudo morando na home do usuário.
- Pendências: `pacman.conf.pacnew` sem revisar; chave compartilhada do rclone (Drive) vai parar em 2026;
  o shell reabriu 18 vezes na semana (a maioria por reinícios de desenvolvimento).

---

## Fase 1 — Arrumar a casa (curta, sem risco) — 3 de 4 feitos em 06/10/2026

1. **Google Drive com chave própria** (rclone `client_id`), antes que pare. — *falta: o Tiago criar a chave no Google Cloud*
2. **Tela de bloqueio à prova de queda**: o bloqueio roda dentro do Quickshell; se ele cair, a sessão
   mostra a tela de erro do Hyprland. Feito: o `orbe-shell` agora bloqueia de novo sozinho.
   Feito: se o Quickshell não voltar em ~20 s (ou desistir depois de 5 quedas) com a sessão bloqueada, o `hyprlock` assume.
3. **Quedas do shell**: feito — cada queda guarda o fim do log do qs em `~/.cache/orbe/shell-crashes/` e o Diagnóstico mostra a última causa.
4. `pacman.conf.pacnew`: feito — ativado `CheckSpace` (cópia em `/etc/pacman.conf.orbe-bak`); a troca dos repositórios fica para a Fase 2.

## Fase 2 — Sair do CachyOS para o Arch puro

Feito numa sessão só, fora de horário de aula, com ponto de restauração antes. Precisa de `sudo`.

| Passo | O que fazer | Como voltar |
|---|---|---|
| 0 | Ponto de restauração no Timeshift + backup | — |
| 1 | Instalar o kernel do Arch (`linux` ou `linux-zen` + headers), gerar entrada no Limine e **dar boot nele** | entrada antiga do kernel CachyOS continua no menu |
| 2 | Trocar o `pacman.conf` pelo do Arch (mantendo Color/ParallelDownloads) e rodar `pacman -Syyuu`: os ~950 pacotes v3 voltam para as versões do Arch | Timeshift |
| 3 | Trocar os pacotes de ajuste do CachyOS pelos do Orbe (tabela abaixo) e remover os `cachyos-*` | Timeshift |
| 4 | Remover `linux-cachyos(-lts)` depois de 2–3 dias usando o kernel novo | reinstalar pelo cache |
| 5 | Rodar o Orbe Doctor: boot, Wi-Fi, som, suspensão, Howdy, tela de login, Hyprland, Quickshell | — |

O que entra no lugar de cada peça do CachyOS:

| CachyOS | No Orbe (Arch puro) |
|---|---|
| `linux-cachyos` | `linux-zen` (bom para desktop) ou `linux` |
| `cachyos-settings` (sysctl, zram, limites, journald) | pacote `orbe-settings` só com o que importa: zram, swappiness, tamanho do journal, limites de áudio |
| `ananicy-cpp` + regras | remover (ganho pequeno num notebook Intel) |
| `scx-scheds` / `scx-manager` | opcional; `scx-scheds` existe no Arch |
| `chwd` (detecção de drivers) | desnecessário aqui (Intel: `mesa` + `vulkan-intel` explícitos); o instalador do Orbe detecta GPU |
| `cachyos-fish-config` / `zsh-config` | configuração de fish do próprio Orbe |
| `cachyos-plymouth-*` | tema Plymouth "orbe" (já existe em `~/.config/hypr/greeter`) |
| `cachyos-hooks` / branding | `/etc/os-release` com **NAME="Orbe"** (pacote `orbe-base`) |
| `cachy-update`, kernel-manager, rate-mirrors | `orbe-update` (já existe) + `reflector` |

Conferido em 06/10/2026: `quickshell`, `hyprland`, `linux-zen`, `scx-scheds`, `limine`, `greetd`, `archiso`,
`archinstall`, `sbctl` e `reflector` estão nos repositórios oficiais do Arch; o `howdy` continua vindo do AUR (como hoje).

Risco: é uma troca grande de pacotes. Com o Timeshift, o pior caso é voltar ao estado anterior em ~10 minutos.

## Fase 3 — O Orbe vira pacotes (o passo mais importante para "sistema completo")

**Andamento (06/10/2026):**
- 3.1 Caminhos centralizados — feito. QML usa `Paths.lib` / `Paths.data`; scripts acham uns aos outros pela própria pasta;
  Hyprland define `ORBE_LIB`/`ORBE_SHELL` e exporta `ORBE_LIB` e `QS_CONFIG_PATH`.
- 3.2 Pacotes — feito: `pkg/orbe-base`, `pkg/orbe-shell`, `pkg/orbe-session` (`pkg/build.sh`). Todas as dependências estão no Arch oficial.
- 3.3 Camadas — feito: módulos do usuário (`~/.config/hypr/modules`) valem por cima dos do sistema;
  `orbe-session` abre o Hyprland com a configuração do sistema para quem não tem a sua; `Hyprland --verify-config` passa como usuário novo.
- 3.4 Repositório `[orbe]` — índice montado localmente (`pkg/repo.sh`). **Falta publicar** (o repositório do GitHub é privado:
  precisa de um lugar público) e **assinar** os pacotes com uma chave GPG.
- Fora dos pacotes por enquanto (precisam virar genéricos): backup no GitHub, Drive, sincronização das notas, Claude na nuvem, tela de login (orbe-greeter).


Hoje o Orbe é uma pasta de configuração na home: instalar é copiar arquivos e atualizar é o Claude editar.
Para virar sistema:

1. **Pacotes do Orbe** (PKGBUILDs no repositório):
   - `orbe-base` — meta-pacote: puxa Hyprland, Quickshell, pipewire, NetworkManager, fontes, ícones etc.;
     instala `/etc/os-release` do Orbe.
   - `orbe-shell` — o Quickshell do Orbe em `/usr/share/orbe/shell` (a home só guarda preferências).
   - `orbe-session` — Hyprland (Lua), scripts em `/usr/lib/orbe`, serviços systemd de usuário.
   - `orbe-settings`, `orbe-greeter` (greetd + tela de login), `orbe-themes` (Plymouth, cursores, ícones, papéis de parede).
2. **Repositório pacman próprio** (`[orbe]`, hospedado no GitHub Releases/Pages, assinado com chave GPG):
   atualizações do Orbe chegam pelo `pacman -Syu` como qualquer pacote.
3. **Configuração em camadas**: padrão do sistema em `/usr/share/orbe` + ajustes do usuário em `~/.config/orbe`.
   Assim um usuário novo já nasce com o Orbe completo, e uma atualização não apaga preferências.
4. **CI no GitHub**: a cada mudança, `qmllint` nos QML, teste de sintaxe dos scripts e build dos pacotes.

## Fase 4 — Instalar em qualquer máquina

1. **ISO do Orbe** com `archiso`: dá boot, mostra o Orbe ao vivo e instala.
2. **Instalador gráfico** (Quickshell, no visual do Orbe) em cima do `archinstall`: disco, usuário, idioma,
   Wi-Fi, fuso; detecta GPU (Intel/AMD/NVIDIA); configura Limine, Timeshift, greeter e Howdy (se houver câmera IR).
3. Assistente de boas-vindas (já existe) no primeiro login: Drive, agenda, tema, papel de parede.

## Fase 5 — Completar o que um sistema precisa

**Feito em 06/10/2026:** barra lateral de 21 itens → 9 categorias com abas + cartão da conta; páginas novas
Som, Energia e bateria, Sua conta (foto, senha, rosto, ligar a agenda), Atualizações, Backup, Apps padrão,
Notificações por app (balão e som / só na central / desligadas) e Segurança; busca que leva às páginas.
Backend em `scripts/orbe-sistema`. Falta: Secure Boot (depois da Fase 2).

**Polimento dos apps (06/10/2026):** 69 cores fixas trocadas pelas do tema (Notas, Arquivos, Calculadora, Loja,
Leitor, Atalhos…); busca padrão (`common/SearchBar`, Ctrl+F) nas Tarefas, Fotos, Aulas e **dentro do PDF** no Leitor;
traduções que faltavam (Apuração, Atalhos); nomes de atalhos sem código cru; Música com "nada tocando" de verdade.


Configurações que ainda faltam (hoje existem: Aparência, Bloqueio, Fontes, Conexões, Monitores, Teclado/mouse,
Impressoras, Câmera, Apps, Armazenamento, Atalhos, Textos rápidos, Tempo de uso, Idioma, Data/hora,
Privacidade, Diagnóstico, Sobre):

- **Som** (saídas/entradas, por app, perfis do Bluetooth) — hoje só pelo menu rápido.
- **Energia e bateria** (perfis, suspensão, tampa, limite de carga).
- **Usuários e contas** (senha, foto, rosto do Howdy, conta Google).
- **Atualizações** (o que vai mudar, histórico, voltar versão).
- **Backup** (GitHub, Drive, pontos de restauração) numa página só.
- **Apps padrão** e **Notificações por app**.
- **Segurança**: firewall (nftables), Secure Boot (`sbctl`), criptografia de disco no instalador.

Apps: em vez de criar apps novos, **polir os que existem** (Files, Notas, Agenda, Tarefas, Fotos, Leitor,
Música, Loja, Monitor, Calculadora, Aulas) com o mesmo padrão: atalhos, busca, arrastar e soltar, tamanhos pequenos.

---

## Ordem sugerida

1. Fase 1 (esta semana).
2. Fase 2 (um fim de tarde sem aulas, com o Claude acompanhando).
3. Fase 3 (algumas sessões; depois dela tudo fica mais fácil de manter).
4. Fase 5 em paralelo, uma página por vez.
5. Fase 4 por último (precisa da Fase 3 pronta).
