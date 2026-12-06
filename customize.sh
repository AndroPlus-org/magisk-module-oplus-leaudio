#!/system/bin/sh
# OPlus LE Audio Unlock — patch libbluetooth_jni.so at install time.
#
# Patch 1 (0x4e22d4): skip the vendor routine that strips LE Audio UUIDs
#   ("adv data modified: removal of lea uuids") from advertising data of
#   devices without an OPPO vendor id / LEA bit.
#   cbnz w2, 0x4e356c  ->  b 0x4e356c
# Patch 2 (0x59c25c): treat every device as LE Audio capable when GATT
#   service discovery results are reported, so PACS/ASCS/CSIS/VCS UUIDs are kept.
#   bl 0x484074  ->  mov w0, #1

LIB=/system/lib64/libbluetooth_jni.so
DST_DIR=$MODPATH/system/lib64
DST=$DST_DIR/libbluetooth_jni.so

# Supported builds: "<sha256 of stock lib>"
# CPH2765 (OPPO Find N6) 16.0.10.500(EX01)
STOCK_SHA="3700bc9bb8aca6adca6b67ac2e5562bde6a3635f7a4f562ab0570934798ba658"
PATCHED_SHA="51f4b02ddb21d2e6b93c9eb112c7a3fdb3029bb89d890ff76548e70704c701b6"

read_hex() {
  # read_hex <file> <offset> <count>
  dd if="$1" bs=1 skip="$2" count="$3" 2>/dev/null | od -An -tx1 | tr -d ' \n'
}

write_bytes() {
  # write_bytes <file> <offset> <octal-escaped bytes>
  printf "$3" | dd of="$1" bs=1 seek="$2" conv=notrunc 2>/dev/null
}

ui_print "- Build: $(getprop ro.build.display.id)"
[ -f "$LIB" ] || abort "! $LIB not found"

SHA=$(sha256sum "$LIB" | cut -d' ' -f1)
ui_print "- libbluetooth_jni.so sha256: $SHA"

mkdir -p "$DST_DIR"
cp -f "$LIB" "$DST" || abort "! failed to copy $LIB"

if [ "$SHA" = "$PATCHED_SHA" ]; then
  ui_print "- Library is already patched (previous module mounted)"
elif [ "$SHA" = "$STOCK_SHA" ]; then
  P1=$((0x4e22d4))
  P2=$((0x59c25c))
  [ "$(read_hex "$DST" $P1 4)" = "c2940035" ] || abort "! unexpected bytes at patch 1"
  [ "$(read_hex "$DST" $P2 4)" = "869ffb97" ] || abort "! unexpected bytes at patch 2"
  write_bytes "$DST" $P1 '\246\004\000\024'
  write_bytes "$DST" $P2 '\040\000\200\122'
  NEW_SHA=$(sha256sum "$DST" | cut -d' ' -f1)
  [ "$NEW_SHA" = "$PATCHED_SHA" ] || abort "! patch verification failed ($NEW_SHA)"
  ui_print "- Patched LE Audio UUID filters"
else
  rm -rf "$MODPATH/system"
  abort "! Unsupported libbluetooth_jni.so. Offsets are build specific."
fi

# Keep the user's earbud volume setting across updates.
OLD_HW=/data/adb/modules/oplus-leaudio-unlock/hw_volume
[ -f "$OLD_HW" ] && cp -f "$OLD_HW" "$MODPATH/hw_volume"

set_perm_recursive "$MODPATH/system" 0 0 0755 0644 u:object_r:system_lib_file:s0
set_perm "$DST" 0 0 0644 u:object_r:system_lib_file:s0
set_perm "$MODPATH/bin/leatool.dex" 0 0 0644
set_perm "$MODPATH/leatool.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755

ui_print "- Reboot, then pair the earbuds again (both LE entries)."
ui_print "- Helper: sh $MODPATH/leatool.sh list"
