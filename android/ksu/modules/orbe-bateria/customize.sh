SKIPUNZIP=0
ui_print "- Orbe Bateria"
ui_print "  Mede a cada 60 s: temperatura, tempo e gasto"
ui_print "  com a tela ligada e desligada."
ui_print "  Zera quando o carregador é ligado."
ui_print "  Painel: toque no módulo no KernelSU."
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/orbe-bateria.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
