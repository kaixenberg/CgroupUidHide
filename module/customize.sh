SKIPUNZIP=0
CONF=/data/adb/cgroupuidhide
SUSFS=/data/adb/ksu/bin/ksu_susfs

# The module only works through SuSFS sus_path_loop, so check for it first.
[ -x "$SUSFS" ] || abort "! ksu_susfs not found at $SUSFS: this module needs SuSFS"
"$SUSFS" show enabled_features 2>/dev/null | grep -qx CONFIG_KSU_SUSFS_SUS_PATH ||
    abort "! The kernel's SuSFS has no SUS_PATH (or SuSFS isn't loaded right now)"
"$SUSFS" 2>&1 | grep -q add_sus_path_loop ||
    abort "! ksu_susfs is too old: it has no add_sus_path_loop"
ui_print "- SuSFS $("$SUSFS" show version 2>/dev/null) with SUS_PATH found"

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
