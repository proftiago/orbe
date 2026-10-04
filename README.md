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

## Cuidados automáticos

- **Atualização segura:** mostra o que muda (peças do sistema em destaque) e as notícias do Arch que pedem algo à mão; cria um ponto de restauração antes de atualizar.
- **Modo Aula automático:** liga Não perturbe, silencia sons e mantém a tela ligada quando uma chamada (Meet, Zoom, Teams) usa o microfone.
- **Orbe Doctor:** a cada 6 h confere ilha, notificações, disco, bateria, backups, Drive, notas, índice da busca e pacotes, e avisa só se algo precisar de atenção.
- **Cobrança do mês:** no dia 1º, aviso de que as aulas do mês anterior estão somadas no Orbe Aulas.

## Apps do Orbe

![Ícones dos apps do Orbe](screenshots/app-icons.png)

Feitos para o sistema, com o mesmo visual (preto, cantos redondos, cor de destaque). O nome segue o
idioma do sistema (Orbe Arquivos / Orbe Files). Abrem como qualquer app (sozinhos ocupam a área de
trabalho; com outras janelas, se encaixam lado a lado) e o layout se ajusta ao espaço (barras laterais
que somem, botões que se juntam, colunas a menos em janelas pequenas).

| App | Atalho | O que faz |
|---|---|---|
| **Orbe Arquivos** | Super + E | Colunas, galeria e lista; etiquetas coloridas; Google Drive; cofre; visualização rápida (espaço) |
| **Orbe Configurações** | ilha › menu rápido | Aparência, tela de bloqueio e login (fonte, tamanho e posição do relógio, widgets), impressoras (busca na rede/USB e instala com um clique, tintas e fila), fontes, teclado, monitores, apps, armazenamento e backup no Drive, idioma, data, atalhos, tempo de uso, câmera, privacidade, textos rápidos, diagnóstico |
| **Orbe Notas** | Super + N | Abre na última nota; menu "/" para inserir (tabela, checklist, data…); barra de formatação ao selecionar; Diário com roteiro, humor, dias seguidos e o "Amanhã" de ontem que ficou pendente; nota da aula oferecida quando a aula começa; apagar com Desfazer e lixeira; sincronizadas com o Drive; editor ao vivo (Markdown), pastas, etiquetas, links entre notas, ditado por voz, modelos, histórico, PDF, cofre |
| **Orbe Calculadora** | Super + C | Resultado ao vivo enquanto digita; porcentagem como no celular (200 + 10% = 220); modo científico (aparece sozinho com a janela larga; Ctrl+S); graus/radianos; histórico que volta com um clique (Ctrl+H); Ctrl+C copia o resultado |
| **Orbe Conversas** | Super + M | WhatsApp (duas contas), Telegram e o que mais quiser (Gmail, Agenda, Sala de Aula, Instagram, Discord… ou qualquer site) numa janela só, estilo Ferdium: barra lateral com não lidas, sessão própria por serviço, notificações na ilha, modo escuro, links no navegador, roda escondido para as notificações chegarem (bandeja). Clique direito: recarregar, silenciar, renomear, mover, remover |
| **Orbe Apuração** | busca: "apuração" | Eleições 2026 ao vivo (dados públicos do TSE): Presidente (Brasil, por região — Norte, Nordeste, Centro-Oeste, Sudeste, Sul —, comparação das 5 regiões com gráfico esquerda × direita, ou por estado), Governador e Senador por estado. Candidatos num espectro esquerda–direita pelo partido (bolha do tamanho dos votos), soma dos votos válidos por bloco e lista com votos, vice/suplentes e situação. Atualiza a cada 30 s. A posição dos partidos fica em quickshell/apuracao/espectro.json (aproximada, editável) |
| **Temas** | Super + T (menu na ilha) | 9 temas completos (Noir, Rosé Pine, Everforest, Catppuccin, Gruvbox, Kanagawa, Nightfox, Nord Darker, Tokyo Night): mudam a ilha, os menus, os apps do Orbe, o terminal e os apps GTK/Qt. Faixa que desce da ilha, como a do calendário: temas lado a lado com rolagem lateral (dá a volta), o do meio vira prévia ao vivo, clique ou Enter aplica, Esc volta, seletor em tela cheia pelo botão do menu e em Configurações › Aparência. Cada tema troca o wallpaper (em menos de 1 s), e toda busca de wallpaper (Wallhaven) só traz imagens nas cores do tema em uso |
| **Orbe Atalhos** | Super + K | Todos os atalhos do sistema, com busca |
| **Orbe Captura** | miniatura da captura › lápis | Seta, caneta, retângulo, texto e borrão |
| **Orbe Cofre** | Arquivos › Cofre | Pasta criptografada (~/Cofre) que abre com o rosto ou a senha |
| **Orbe Boas-vindas** | primeiro login | Idioma, Wi-Fi, rosto, Google Drive e aparência num computador novo |
| **Orbe Web Apps** | busca › colar um site | Qualquer site vira app (ex.: YouTube Music) |
| **Orbe Monitor** | busca › "monitor" | Gráficos de CPU, memória, rede, disco, temperatura e energia; apps com busca e encerrar |
| **Orbe Música** | busca › "música" | Player em janela: capa, controles, volume, letra sincronizada e visualizador |
| **Orbe Loja** | busca › "loja" | Destaques por categoria; busca no repositório, AUR e Flathub; instalados; atualizações |
| **Orbe Leitor** | abre os PDFs | Caneta, marca-texto, texto e comentários gravados dentro do PDF; cópia "-corrigido" |
| **Orbe Tarefas** | busca › "tarefas" | Tarefas escritas do jeito que se fala ("amanhã 15h !! #Aulas"); hoje, 7 dias, listas; hora vira lembrete na ilha |
| **Orbe Agenda** | busca › "agenda" | Dia, semana, mês e lista; agenda local com repetição e lembretes; Google Agenda, tarefas e feriados; criar escrevendo ("Reunião sexta 15h") |
| **Orbe Fotos** | busca › "fotos" | Galeria por mês, álbuns, favoritas e Google Drive; girar, recortar, brilho, contraste; wallpaper e celular |
| **Orbe Aulas** | Super + A | Alunos e aulas do mês tirados da agenda; presença, valor por aula, total e mensagem de cobrança com Pix (copiar ou WhatsApp) |
| **Orbe Quadro** | Super + B | Quadro branco, preto ou lousa; caneta, marca-texto, formas, texto; páginas; exporta PDF |
| **Orbe Gravador** | Super + R | Grava a aula com microfone, som do computador e câmera no canto; pasta por aluno; cortar início/fim |
| **Orbe Digitalizar** | busca › "digitalizar" | Escaneia uma ou várias páginas (documento, colorido, foto) e salva em PDF com texto pesquisável ou JPG |
| **Orbe Visualizador** | abre as imagens | Passa pelas fotos da pasta na ordem do Arquivos; zoom, girar, editar, informações, wallpaper, celular, apresentação; abre HEIC, WebP, AVIF |

### Na ilha

| Painel | Atalho |
|---|---|
| Busca: apps (e ações, "chrome nova janela anônima"), arquivos e o que está escrito neles, contas ("raiz de 2", "5!"), câmbio, unidades ("5'11\" em cm"), fusos ("hora em Lisboa"), datas ("dias até 28/11"), janelas abertas ("w chrome"), atalhos da web ("yt …", "wiki …", "tr …"), emojis ("emoji fogo"), fechar programa ("fechar chrome"), lembretes, `:textos`; "?" mostra tudo com exemplos | Super + Espaço |
| Menu rápido e notificações | bolinha da direita |
| Calendário, agenda, clima, timer | clique na ilha |
| Player, letras e visualizador | bolinha da esquerda |
| Estilo, wallpapers e cores | clique direito na ilha |
| Área de transferência | Super + Shift + V |
| Emojis | Super + . |
| Monitor do sistema (e bateria por app) | Ctrl + Shift + Esc |
| Trocar de janela | Alt + Tab |
| Nota rápida | Super + Shift + N |
| Resumo do dia (aparece sozinho na primeira entrada do dia) | busca › "resumo" |
| Voltar a um ponto de restauração | busca › "restaurar" |
| Visão geral das áreas de trabalho | Super + Tab |
| Barra de apps (ligar em Configurações › Aparência) | Super + Shift + D |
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
