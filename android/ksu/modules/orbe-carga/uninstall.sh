#!/system/bin/sh
# Ao remover: garante que o celular volta a carregar.
PS=/sys/class/power_supply/battery
[ -w $PS/input_suspend ] && echo 0 > $PS/input_suspend
[ -w $PS/charging_enabled ] && echo 1 > $PS/charging_enabled
[ -w $PS/battery_charging_enabled ] && echo 1 > $PS/battery_charging_enabled
