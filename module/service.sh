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

ID=cgroupuidhide
CONF=/data/adb/$ID
SUSFS=/data/adb/ksu/bin/ksu_susfs
CG=/sys/fs/cgroup/apps
FULL_EVERY=120   # seconds between full checks
POLL=5           # seconds between checks for new uid_N folders

mkdir -p "$CONF"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
LOG=$CONF/log
HIDDEN=$CONF/hidden   # first line is the boot id, then one UID per line

log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"; }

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

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 5; done
[ -x "$SUSFS" ] || { log "ksu_susfs missing, exiting"; exit 1; }
[ -d "$CG" ] || { log "$CG missing, exiting"; exit 1; }
log "watcher started (pid $$)"

targets() {
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$CONF/targets.txt" 2>/dev/null | grep -v '^$'
}

# UIDs (one per line) that some target can't see, in the target's own user range.
invisible() {
    for user in $(ls /data/user 2>/dev/null); do
        case "$user" in *[!0-9]*) continue ;; esac
        for pkg in $(targets); do
            uid=$(cmd package list packages -U --user "$user" "$pkg" 2>/dev/null |
                  grep -m 1 "^package:$pkg uid:" | sed 's/.* uid://; s/,.*//')
            [ -n "$uid" ] || continue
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
    n=0
    for uid in $(invisible); do
        grep -qx "$uid" "$HIDDEN" && continue
        if "$SUSFS" add_sus_path_loop "$CG/uid_$uid" >/dev/null 2>&1; then
            echo "$uid" >> "$HIDDEN"
            n=$((n + 1))
        else
            log "add_sus_path_loop failed for uid_$uid"
        fi
    done
    [ "$n" -gt 0 ] && log "hid $n new uid folders ($(($(wc -l < "$HIDDEN") - 1)) this boot)"
}

last=""
since=$FULL_EVERY
while :; do
    if [ -e /data/adb/modules/$ID/disable ] || [ -e /data/adb/modules/$ID/remove ]; then
        log "module disabled or removed, exiting"
        exit 0
    fi
    now=$(ls "$CG" | cksum)
    if [ "$now" != "$last" ] || [ "$since" -ge "$FULL_EVERY" ]; then
        check
        last=$now
        since=0
    fi
    sleep "$POLL"
    since=$((since + POLL))
done
