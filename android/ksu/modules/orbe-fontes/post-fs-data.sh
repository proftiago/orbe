#!/system/bin/sh
# Põe a fonte escolhida no lugar da Roboto (a fonte "sans-serif" do sistema).
# Fontes variáveis (eixo wght): negrito e fino continuam funcionando.
MOD=${0%/*}
f=$(cat "$MOD/escolha.txt" 2>/dev/null)
[ -n "$f" ] && [ -f "$MOD/fontes/$f.ttf" ] && mount -o bind "$MOD/fontes/$f.ttf" /system/fonts/Roboto-Regular.ttf
