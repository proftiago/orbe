SKIPUNZIP=0
ui_print "- Orbe Energia"
ui_print "  O app é instalado/atualizado no próximo boot"
ui_print "  (ou já, se o Android estiver ligado)."
# Instala na hora quando possível (o KernelSU instala com o Android ligado)
if [ "$(getprop sys.boot_completed)" = 1 ]; then
    sh "$MODPATH/instalar.sh" && ui_print "  App instalado." || ui_print "  O app entra no próximo boot."
fi
