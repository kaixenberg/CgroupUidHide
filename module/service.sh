#!/system/bin/sh
# Hides /sys/fs/cgroup/apps/uid_N for every app UID that a target app cannot see.
#
# Android keeps a uid_N cgroup folder for every app that has run since boot,
# including apps hidden from the target (Hide My Applist etc.) and apps
# uninstalled since boot. A target that walks uid_10000..uid_19999 and finds a
# folder whose UID has no visible package knows something is hidden. For each
# target, this lists the packages the target's own UID can see and adds a SuSFS
# sus_path_loop entry for every uid_N folder with no visible package.
#
# Runs as one daemon: at boot from service.sh, and right away from customize.sh.
# It also writes its state into the module description and $CONF/status.

ID=cgroupuidhide
CONF=/data/adb/$ID
SUSFS=/data/adb/ksu/bin/ksu_susfs
CG=/sys/fs/cgroup/apps
FULL_EVERY=120   # seconds between full checks
POLL=5           # seconds between checks for new uid_N folders or target changes
DESC="Hides /sys/fs/cgroup/apps/uid_N folders of apps that the watched apps can't see, so a hidden app's UID can't be found through its cgroup folder. Needs SuSFS."

mkdir -p "$CONF"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
LOG=$CONF/log
HIDDEN=$CONF/hidden   # first line is the boot id, then one UID per line

log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"; }

# status <state> <text>: state is one of active, waiting, error, stopped.
status() {
    printf 'state=%s\ntext=%s\npid=%s\ntime=%s\n' "$1" "$2" "$$" "$(date +%s)" > "$CONF/status"
    case "$1" in
        active) icon="✅" ;; waiting) icon="⏳" ;; stopped) icon="⏸️" ;; *) icon="❌" ;;
    esac
    line="description=$icon $2 | $DESC"
    for d in /data/adb/modules/$ID /data/adb/modules_update/$ID; do
        [ -f "$d/module.prop" ] || continue
        grep -qxF "$line" "$d/module.prop" && continue
        grep -v '^description=' "$d/module.prop" > "$d/module.prop.tmp"
        echo "$line" >> "$d/module.prop.tmp"
        mv -f "$d/module.prop.tmp" "$d/module.prop"
    done
}

# 0 = usable, 1 = no ksu_susfs, 2 = kernel lacks SUS_PATH (or SuSFS not loaded),
# 3 = ksu_susfs too old for add_sus_path_loop.
susfs_check() {
    [ -x "$SUSFS" ] || return 1
    "$SUSFS" show enabled_features 2>/dev/null | grep -qx CONFIG_KSU_SUSFS_SUS_PATH || return 2
    "$SUSFS" 2>&1 | grep -q add_sus_path_loop || return 3
    return 0
}

for bb in /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/magisk/busybox; do
    [ -x "$bb" ] && break
done

# One watcher per boot: a new one (install or update) replaces the old one.
if read -r b pid 2>/dev/null < "$CONF/pid" && [ "$b" = "$BOOT" ] &&
   grep -q "$ID" "/proc/$pid/cmdline" 2>/dev/null; then
    kill "$pid" 2>/dev/null
fi
echo "$BOOT $$" > "$CONF/pid"

# SuSFS can't remove entries, so the list of UIDs added this boot is kept to
# avoid adding the same path twice.
if [ "$(head -n 1 "$HIDDEN" 2>/dev/null)" != "$BOOT" ]; then
    echo "$BOOT" > "$HIDDEN"
    : > "$LOG"
fi

# Installed without a reboot: the manager keeps showing /data/adb/modules/$ID,
# which only holds module.prop until the next boot moves the new copy in. Copy
# the WebUI there so it works now; the next boot replaces the folder anyway.
MODDIR=${0%/*}
case "$MODDIR" in
    /data/adb/modules_update/*)
        sleep 3   # let the manager finish creating its folder
        if [ -d "/data/adb/modules/$ID" ] && [ -d "$MODDIR/webroot" ]; then
            rm -rf "/data/adb/modules/$ID/webroot"
            cp -r "$MODDIR/webroot" "/data/adb/modules/$ID/webroot"
        fi
        ;;
esac

status waiting "Waiting for boot to finish"
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
[ -d "$CG" ] || { status error "$CG doesn't exist on this ROM"; log "$CG missing, exiting"; exit 1; }

# SuSFS may be a module that loads late, so keep checking instead of giving up.
logged=""
while :; do
    susfs_check; rc=$?
    [ "$rc" = 0 ] && break
    case "$rc" in
        1) msg="ksu_susfs not found" ;;
        2) msg="SuSFS SUS_PATH isn't available in this kernel" ;;
        3) msg="ksu_susfs is too old (no add_sus_path_loop)" ;;
    esac
    status error "$msg"
    [ "$logged" = "$rc" ] || { log "$msg; checking again every 30 s"; logged=$rc; }
    sleep 30
done
log "watcher started (pid $$)"

targets() {
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$CONF/targets.txt" 2>/dev/null | grep -v '^$'
}

# UIDs (one per line) that some target can't see, in the target's own user range.
# Also sets WATCHED to the number of installed (target, user) pairs.
invisible() {
    for user in $(ls /data/user 2>/dev/null); do
        case "$user" in *[!0-9]*) continue ;; esac
        for pkg in $(targets); do
            uid=$(cmd package list packages -U --user "$user" "$pkg" 2>/dev/null |
                  grep -m 1 "^package:$pkg uid:" | sed 's/.* uid://; s/,.*//')
            [ -n "$uid" ] || continue
            echo "$pkg" >> "$CONF/.watched"
            lo=$((user * 100000 + 10000)); hi=$((user * 100000 + 19999))
            "$bb" setuidgid "$uid" cmd package list packages -U --user "$user" 2>/dev/null |
                sed -n 's/.* uid://p' | tr ',' '\n' | sort -u > "$CONF/.visible"
            [ -s "$CONF/.visible" ] || continue   # don't hide everything if the call failed
            ls "$CG" | sed -n 's/^uid_\([0-9]*\)$/\1/p' |
                awk -v lo="$lo" -v hi="$hi" '$1 >= lo && $1 <= hi' | sort -u |
                comm -23 - "$CONF/.visible"
        done
    done | sort -u
    rm -f "$CONF/.visible"
}

check() {
    : > "$CONF/.watched"
    n=0; failed=0
    for uid in $(invisible); do
        grep -qx "$uid" "$HIDDEN" && continue
        if "$SUSFS" add_sus_path_loop "$CG/uid_$uid" >/dev/null 2>&1; then
            echo "$uid" >> "$HIDDEN"
            n=$((n + 1))
        else
            failed=$((failed + 1))
            log "add_sus_path_loop failed for uid_$uid"
        fi
    done
    total=$(($(wc -l < "$HIDDEN") - 1))
    apps=$(sort -u "$CONF/.watched" | wc -l)
    rm -f "$CONF/.watched"
    [ "$n" -gt 0 ] && log "hid $n new uid folders ($total this boot)"
    if [ "$failed" -gt 0 ]; then
        status error "SuSFS refused $failed folders · $total hidden"
    elif [ "$apps" -eq 0 ]; then
        status waiting "None of the target apps are installed · $total folders hidden"
    else
        status active "Watching $apps app(s) · $total folders hidden"
    fi
}

last=""
since=$FULL_EVERY
while :; do
    if [ -e /data/adb/modules/$ID/disable ] || [ -e /data/adb/modules/$ID/remove ]; then
        log "module disabled or removed, exiting"
        status stopped "Stopped until reboot · hidden folders stay hidden until then"
        exit 0
    fi
    now=$({ ls "$CG"; cat "$CONF/targets.txt" 2>/dev/null; ls "$CONF/rescan" 2>/dev/null; } | cksum)
    if [ "$now" != "$last" ] || [ "$since" -ge "$FULL_EVERY" ]; then
        rm -f "$CONF/rescan"
        check
        last=$({ ls "$CG"; cat "$CONF/targets.txt" 2>/dev/null; } | cksum)
        since=0
    fi
    sleep "$POLL"
    since=$((since + POLL))
done
