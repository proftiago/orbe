#!/usr/bin/env bash
# Orbe Spin (Minflair): monta o spin isolado em ~/.config/orbe-spin a partir do upstream.
# O Orbe principal (~/.config/hypr, ~/.config/quickshell) nunca é tocado.
#   ./build.sh          monta / atualiza a cópia
#   ./build.sh --pull   atualiza o upstream antes (git pull)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UP="$HERE/minflair"
DEST="${ORBE_SPIN_DEST:-$HOME/.config/orbe-spin}"

[ -d "$UP" ] || git clone -q --depth 1 https://github.com/t4lentles5/minflair "$UP"
[ "${1:-}" = "--pull" ] && git -C "$UP" pull -q --ff-only

# preferências do usuário feitas dentro do spin sobrevivem à remontagem
keep="$(mktemp -d)"
for f in hypr/userprefs.lua hypr/colors.lua hypr/colors.conf hypr/envs.lua; do
    [ -f "$DEST/$f" ] && install -D "$DEST/$f" "$keep/$f"
done

rm -rf "$DEST.new"
mkdir -p "$DEST.new"
cp -r "$UP/config/hypr" "$UP/config/quickshell" "$DEST.new/"

# 1) caminhos: tudo para ~/.config/orbe-spin e ~/.cache/orbe-spin
find "$DEST.new" -type f \( -name '*.qml' -o -name '*.js' -o -name '*.py' -o -name '*.sh' -o -name '*.lua' -o -name '*.conf' -o -name '*.desktop' \) -print0 |
    xargs -0 sed -i \
        -e 's#\.config/hypr/#.config/orbe-spin/hypr/#g' \
        -e 's#\.config}/hypr/#.config}/orbe-spin/hypr/#g' \
        -e 's#\.config/quickshell/#.config/orbe-spin/quickshell/#g' \
        -e 's#\.cache/quickshell#.cache/orbe-spin#g' \
        -e 's#Pictures/Wallpapers#Pictures/wallpapers#g' \
        -e 's#"\.config", "hypr"#".config", "orbe-spin", "hypr"#g' \
        -e 's#"\.config", "quickshell"#".config", "orbe-spin", "quickshell"#g' \
        -e 's#"\.cache", "quickshell"#".cache", "orbe-spin"#g' \
        -e 's#"\.config" / "hypr"#".config" / "orbe-spin" / "hypr"#g' \
        -e 's#"\.cache" / "quickshell"#".cache" / "orbe-spin"#g'

# 2) temas: só a barra e o Hyprland do spin mudam de cor; GTK, Qt, kitty, fontes e
#    cursor são compartilhados com o Orbe e ficam como estão
sed -i -E 's/^(\s+)(kitty|gtk|nvim|starship|qt|btop|lazygit|sddm)\.apply\(/\1pass  # orbe-spin: \2.apply(/' \
    "$DEST.new/quickshell/Scripts/theme/apply_theme.py"
for f in apply_font.py apply_cursor.py; do
    sed -i '0,/^def main/s//def main():\n    return  # orbe-spin: não mexe nas fontes\/cursor do Orbe\n\ndef _main_upstream/' \
        "$DEST.new/quickshell/Scripts/theme/$f"
done

# 3) ajustes para o PC do Tiago (só na primeira montagem: depois valem os arquivos guardados)
H="$DEST.new/hypr"
sed -i -e 's/kb_model = "pc105"/kb_model = "abnt2"/' \
       -e 's/kb_layout = "us,es"/kb_layout = "br",\n\t\tkb_variant = "abnt2"/' "$H/userprefs.lua"
Q="$DEST.new/quickshell/Core/Services"
sed -i 's/property string keyboardLayout: "us"/property string keyboardLayout: "br"/' "$Q/HyprlandService.qml"
sed -i 's/property var enabledKbLayouts: \["us", "latam"\]/property var enabledKbLayouts: ["br"]/' "$Q/SettingsService.qml"
sed -i 's/property string cursorTheme: "Bibata-Modern-Classic"/property string cursorTheme: "WhiteSur-cursors"/' "$Q/SettingsService.qml"
sed -i -e 's/"Bibata-Modern-Classic"/"WhiteSur-cursors"/' -e 's/"qt5ct"/"qt6ct"/' "$H/envs.lua"
cat >> "$H/envs.lua" <<'EOF'
-- orbe-spin: qs e qs ipc sem -p apontam para o shell do spin
hl.env("QS_CONFIG_PATH", os.getenv("HOME") .. "/.config/orbe-spin/quickshell")
EOF
# monitores: o mesmo layout do Orbe (notebook embaixo, externo em cima)
printf '%s\n' 'dofile(os.getenv("HOME") .. "/.config/hypr/modules/monitors.lua")' \
    '-- ao recarregar o Hyprland as regras base voltam: arruma de novo na hora' \
    'pcall(ORBE_DISPLAY, "extend")' > "$H/monitors.lua"
# a escala do Minflair reescrevia o monitors.lua e desfazia esse layout
printf '#!/bin/sh\n# orbe-spin: monitores e escala seguem o Orbe (hypr/modules/monitors.lua)\nexit 0\n' > "$DEST.new/quickshell/Scripts/system/hypr_scale.sh"
# bloqueio: a tela de bloqueio do próprio Minflair, não o hyprlock
sed -i 's#hyprlock#socat - UNIX-CONNECT:/tmp/quickshell_lockScreen#' "$H/hypridle.conf"
sed -i 's#exec_cmd("hypridle")#exec_cmd("hypridle -c " .. os.getenv("HOME") .. "/.config/orbe-spin/hypr/hypridle.conf")#' "$H/autostart.lua"

# atalhos: os mesmos do Orbe
cp "$HERE/overrides/keybinds.lua" "$H/keybinds.lua"

python3 "$HERE/patches/multimonitor.py" "$DEST.new/quickshell"

for f in $(cd "$keep" && find . -type f); do install -D "$keep/$f" "$DEST.new/$f"; done
rm -rf "$keep"

rm -rf "$DEST.old"
[ -d "$DEST" ] && mv "$DEST" "$DEST.old"
mv "$DEST.new" "$DEST"
mkdir -p "$HOME/.cache/orbe-spin"
echo "orbe-spin montado em $DEST ($(git -C "$UP" log -1 --format=%h))"
