SKIPUNZIP=0
CONF=/data/adb/cgroupuidhide

[ -x /data/adb/ksu/bin/ksu_susfs ] || abort "! ksu_susfs not found: this module needs SuSFS"

mkdir -p "$CONF"
if [ ! -f "$CONF/targets.txt" ]; then
    cp "$MODPATH/targets.txt" "$CONF/targets.txt"
    ui_print "- Created $CONF/targets.txt"
else
    ui_print "- Keeping existing $CONF/targets.txt"
fi
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755

# The watcher starts now; a running copy from an older version is replaced.
if [ "$BOOTMODE" = true ]; then
    ui_print "- Starting the watcher"
    setsid sh "$MODPATH/service.sh" </dev/null >/dev/null 2>&1 &
fi
