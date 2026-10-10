SKIPUNZIP=0
ui_print "- Orbe Leve"
ui_print "  Escolha os apps no painel: toque no módulo no KernelSU."
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/leve.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
