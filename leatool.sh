#!/system/bin/sh
# Run the LE Audio helper as the system uid.
#   sh leatool.sh list
#   sh leatool.sh connect <MAC>
#   sh leatool.sh connect-all
#   sh leatool.sh classic-off <MAC> | classic-on <MAC>
#   sh leatool.sh policy <MAC> <profileId> <value>
MODDIR=${0%/*}
DEX="$MODDIR/bin/leatool.dex"

if [ "$(id -u)" = "1000" ]; then
  CLASSPATH="$DEX" exec app_process /system/bin LeaTool "$@"
fi
exec su 1000 -c "CLASSPATH='$DEX' app_process /system/bin LeaTool $*"
