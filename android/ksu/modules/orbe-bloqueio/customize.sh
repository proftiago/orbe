SKIPUNZIP=0
ui_print "- Orbe Bloqueio"
n=$(grep -c '^0\.0\.0\.0 ' "$MODPATH/system/etc/hosts" 2>/dev/null)
ui_print "  $n endereços de anúncio e rastreio bloqueados"
ui_print "  Vale depois de reiniciar o celular."
ui_print "  Algum app ou site parou? Desative o módulo no KernelSU."
set_perm "$MODPATH/system/etc/hosts" 0 0 0644
set_perm "$MODPATH/action.sh" 0 0 0755
