#!/system/bin/sh
# Action button (Magisk / KernelSU): reconnect bonded LE Audio earbuds.
# ColorOS only auto-reconnects on Targeted Announcements, which many
# third-party earbuds never send, so a manual connect is needed after
# Bluetooth restarts.
MODDIR=${0%/*}
HW_VOLUME=$(cat "$MODDIR/hw_volume" 2>/dev/null)
echo "Connecting LE Audio devices (earbud volume: ${HW_VOLUME:-unchanged})..."
sh "$MODDIR/leatool.sh" connect-all $HW_VOLUME
