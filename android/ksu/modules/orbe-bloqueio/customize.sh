SKIPUNZIP=0
ui_print "- Orbe Bloqueio 2"
ui_print "  Anúncios e rastreadores bloqueados pelo DNS privado"
ui_print "  da AdGuard: sem gasto de bateria no celular."
ui_print "  Vale depois de reiniciar."
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
