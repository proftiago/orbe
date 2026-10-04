#!/usr/bin/env bash
# Reinstala o Orbe · Fast OS num CachyOS/Arch novo, a partir deste backup.
#   git clone <este repositório> ~/Orbe && ~/Orbe/install.sh
#
# Passos (cada parte de sistema pergunta antes):
#   1. pacotes oficiais e do AUR usados pelo Orbe
#   2. a configuração na sua pasta pessoal (a atual vai para ~/.orbe-antes-<data>)
#   3. ajustes de sistema: bateria sem senha, limpeza semanal, snapshots,
#      firewall do KDE Connect, menu de boot rápido
#   4. tela de login + animação de boot (hypr/greeter/install.sh)
#   5. rosto (Howdy) no sudo e na tela de bloqueio — depois de cadastrar o rosto
set -euo pipefail
cd "$(dirname "$0")"
REPO=$(pwd)

ask() { read -r -p "$1 [S/n] " a; [[ -z "$a" || "$a" =~ ^[SsYy] ]]; }
step() { printf '\n\033[1m==> %s\033[0m\n' "$1"; }

[ "$(id -u)" != 0 ] || { echo "Rode como seu usuário (o script pede o sudo quando precisa)."; exit 1; }
command -v pacman >/dev/null || { echo "Este script é para CachyOS/Arch."; exit 1; }

# ---------------------------------------------------------------- 1. pacotes
step "Pacotes"
if ask "Instalar os pacotes oficiais usados pelo Orbe?"; then
    # Só os que existem nos repositórios deste sistema
    mapfile -t pkgs < <(comm -12 <(sort packages/pacman.txt) <(pacman -Slq | sort -u))
    sudo pacman -S --needed "${pkgs[@]}"
fi
if [ -s packages/aur.txt ] && ask "Instalar os pacotes do AUR (yay)?"; then
    if ! command -v yay >/dev/null; then
        sudo pacman -S --needed git base-devel
        tmp=$(mktemp -d); git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay"
        (cd "$tmp/yay" && makepkg -si --noconfirm)
    fi
    yay -S --needed $(grep -vE '^(yay|yay-bin)$' packages/aur.txt)
fi

# ---------------------------------------------------------------- 2. home
step "Configuração na pasta pessoal"
if ask "Copiar a configuração do Orbe para $HOME?"; then
    backup="$HOME/.orbe-antes-$(date +%Y%m%d-%H%M%S)"
    # Guarda o que seria sobrescrito
    (cd home && find . -type f) | while read -r f; do
        if [ -e "$HOME/$f" ]; then mkdir -p "$backup/$(dirname "$f")"; cp -p "$HOME/$f" "$backup/$f"; fi
    done
    rsync -a home/ "$HOME/" --exclude '.local/state'
    # Preferências do shell vão para a pasta de estado do Quickshell
    mkdir -p "$HOME/.local/state/quickshell/by-shell/orbe"
    cp -p home/.local/state/quickshell/*.json "$HOME/.local/state/quickshell/by-shell/orbe/" 2>/dev/null || true
    fc-cache -f >/dev/null
    xdg-mime default files.desktop inode/directory || true
    systemctl --user daemon-reload
    systemctl --user enable --now orbe-clean.timer orbe-backup.timer orbe-daily.timer orbe-notes-sync.timer orbe-print-watch.service 2>/dev/null || true
    # As notificações são da ilha: outro daemon (mako) não pode pegar o lugar
    systemctl --user mask mako.service 2>/dev/null || true
    # Tema Orbe no navegador Zen (se ele estiver instalado)
    command -v zen-browser >/dev/null && "$HOME/.config/hypr/scripts/orbe-zen" install >/dev/null 2>&1 || true
    command -v firefox >/dev/null && "$HOME/.config/hypr/scripts/orbe-firefox" >/dev/null 2>&1 || true
    [ -d "$backup" ] && echo "Arquivos antigos guardados em $backup"
fi

# ---------------------------------------------------------------- 3. sistema
step "Ajustes de sistema"
S="$REPO/home/.config/hypr/system"
if ask "Bateria: trocar o modo de carga sem senha (regra do udev)?"; then
    sudo install -m644 "$S/99-orbe-battery.rules" /etc/udev/rules.d/
    sudo udevadm control --reload && sudo udevadm trigger --subsystem-match=power_supply
fi
if ask "Limpeza semanal do cache de pacotes (paccache.timer)?"; then
    sudo install -Dm644 "$REPO/system/etc/systemd/system/paccache.service.d/orbe.conf" /etc/systemd/system/paccache.service.d/orbe.conf
    sudo systemctl daemon-reload && sudo systemctl enable --now paccache.timer
fi
if ask "Snapshots do sistema (Timeshift + snapshot antes de cada atualização)?"; then
    sudo pacman -S --needed timeshift
    command -v yay >/dev/null && yay -S --needed timeshift-autosnap
    sudo install -Dm644 "$S/timeshift/timeshift.json" /etc/timeshift/timeshift.json
    echo "Atenção: confira o disco em /etc/timeshift/timeshift.json (backup_device_uuid = UUID da raiz: $(findmnt -no UUID /))"
    sudo sed -i "s/\"backup_device_uuid\" : \"[^\"]*\"/\"backup_device_uuid\" : \"$(findmnt -no UUID /)\"/" /etc/timeshift/timeshift.json
    [ -f /etc/timeshift-autosnap.conf ] && sudo sed -i 's/^updateGrub=.*/updateGrub=false/; s/^minHoursBetweenSnapshots=.*/minHoursBetweenSnapshots=6/' /etc/timeshift-autosnap.conf
    sudo install -m644 "$S/timeshift/timeshift-check.service" "$S/timeshift/timeshift-check.timer" /etc/systemd/system/
    sudo systemctl daemon-reload && sudo systemctl enable --now timeshift-check.timer
fi
if ask "Checagem automática depois das atualizações (gancho do pacman)?"; then
    sudo install -Dm644 "$S/zz-orbe-health.hook" /etc/pacman.d/hooks/zz-orbe-health.hook
    sudo install -d -m755 /var/lib/orbe
fi
if command -v ufw >/dev/null && ask "Firewall: liberar o KDE Connect na rede local?"; then
    sudo ufw allow 1714:1764/udp comment "KDE Connect"
    sudo ufw allow 1714:1764/tcp comment "KDE Connect"
fi
if [ -f /boot/limine.conf ] && ask "Menu de boot (Limine) de 5 s para 1 s?"; then
    sudo cp -n /boot/limine.conf /boot/limine.conf.bak
    sudo sed -i 's/^timeout: .*/timeout: 1/' /boot/limine.conf
fi

# ---------------------------------------------------------------- 4. login
step "Tela de login e animação de boot"
if ask "Instalar a tela de login do Orbe (troca o gerenciador de login atual)?"; then
    sudo "$HOME/.config/hypr/greeter/install.sh"
fi

# ---------------------------------------------------------------- 5. rosto
step "Desbloqueio pelo rosto (Howdy)"
echo "O rosto não vai no backup. Para ligar:"
echo "  1. yay -S howdy-next && sudo howdy add"
echo "  2. em /etc/pam.d/sudo e /etc/pam.d/hyprlock, antes da primeira linha 'auth':"
echo "       auth  sufficient  pam_howdy.so workaround=native"
echo "     (a tela de login já vem com o rosto no install.sh do greeter)"

step "Pronto"
echo "Saia da sessão e entre de novo para tudo carregar (ou reinicie)."
echo "Agenda: ~/.config/hypr/scripts/orbe-info set-calendar \"LINK_ICAL\""
