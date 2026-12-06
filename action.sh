#!/system/bin/sh
# Action button (Magisk / KernelSU): reconnect bonded LE Audio earbuds.
# ColorOS only auto-reconnects on Targeted Announcements, which many
# third-party earbuds never send, so a manual connect is needed after
# Bluetooth restarts.
MODDIR=${0%/*}
echo "Connecting LE Audio devices..."
sh "$MODDIR/leatool.sh" connect-all
