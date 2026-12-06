#!/system/bin/sh
# Make sure com.android.bluetooth really runs the patched library.
#
# When root (e.g. a temporary KernelSU) mounts modules after zygote has already
# unshared its mount namespace, the systemless mount never reaches zygote or the
# Bluetooth process forked from it. Temporary root tools may also restart the
# framework after boot. So watch for a while: bind-mount the patched library into
# every zygote namespace, restart Bluetooth while it runs the stock library, and
# once it is stable on the patched one, reconnect LE Audio earbuds.
export PATH=/system/bin:/system/xbin:/data/adb/ksu/bin:$PATH
MODDIR=${0%/*}
LIB=/system/lib64/libbluetooth_jni.so
SRC=$MODDIR/system/lib64/libbluetooth_jni.so
LOG=$MODDIR/service.log
LOCK=/dev/oplus-leaudio-unlock.lock

log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"; }
sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }

# Root managers may start late_start scripts more than once; run a single watcher per boot.
mkdir "$LOCK" 2>/dev/null || exit 0

: > "$LOG"
[ -f "$SRC" ] || { log "patched library missing"; exit 0; }
PATCHED=$(sha "$SRC")

STABLE=0
for i in $(seq 1 120); do
  sleep 5
  [ "$(getprop sys.boot_completed)" = "1" ] || continue

  for Z in $(pidof zygote64) $(pidof zygote); do
    if [ "$(sha /proc/$Z/root$LIB)" != "$PATCHED" ]; then
      nsenter -t "$Z" -m -- mount --bind "$SRC" "$LIB" \
        && log "bind-mounted into zygote pid $Z" \
        || log "bind mount failed for zygote pid $Z"
    fi
  done

  BT=$(pidof com.android.bluetooth)
  if [ -z "$BT" ]; then
    STABLE=0
    continue
  fi
  if [ "$(sha /proc/$BT/root$LIB)" != "$PATCHED" ]; then
    log "restarting com.android.bluetooth (pid $BT, stock library)"
    kill "$BT"
    STABLE=0
    continue
  fi

  # Require the patched Bluetooth process to stay up for ~30 s before reconnecting.
  if [ "$BT" = "$LAST_BT" ]; then
    STABLE=$((STABLE + 1))
  else
    STABLE=0
    LAST_BT=$BT
  fi
  if [ "$STABLE" -ge 6 ]; then
    log "bluetooth pid $BT runs the patched library"
    HW_VOLUME=$(cat "$MODDIR/hw_volume" 2>/dev/null)
    log "$(sh "$MODDIR/leatool.sh" connect-all $HW_VOLUME 2>&1 | tr '\n' ' ')"
    exit 0
  fi
done
log "gave up waiting for a stable patched Bluetooth process"
