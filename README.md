# Cgroup UID Hide

A KernelSU module that closes a hidden-app side channel in
`/sys/fs/cgroup/apps`.

## The problem

Android creates a `/sys/fs/cgroup/apps/uid_N` folder for every app that runs,
and keeps it until reboot, even after the app is uninstalled. Some security
SDKs (Protectt.ai, used by Paytm and BHIM) check `uid_10000` to `uid_19999`
with `fstatat`. When a folder exists but no visible package has that UID, the
SDK knows an app is hidden from it, for example by Hide My Applist, and the
app closes itself.

Whether this works depends on the ROM's SELinux policy. Where the policy
denies apps `search` on `/sys/fs/cgroup` (`cgroup_v2`), the sweep sees
nothing. Where it's allowed (HyperOS, for example), hidden apps leak.

## What it does

A small watcher, started at boot and right after install:

1. For each package in `/data/adb/cgroupuidhide/targets.txt` and each user it
   is installed for, lists the packages that the target's own UID can see.
   That list already reflects HMA or any other hiding.
2. Adds a SuSFS `sus_path_loop` entry for `uid_N` of every package the target
   can't see, even if that app hasn't run yet, plus every existing folder
   with no package (apps uninstalled since boot). SuSFS re-applies these
   entries by path whenever zygote starts an app, so a folder created later
   is hidden before the target can look.
   Android deletes a `uid_N` folder when its app's last process dies and
   creates a new one on the next start. The SuSFS LKM (susfs4ksu-for-lkm)
   keeps a rule on the inode it first found, so the watcher also watches
   `/sys/fs/cgroup/apps` and re-registers a hidden UID's rule as soon as its
   folder is created (`/proc/susfs_path`). With built-in SuSFS it flags the
   new folder directly.
3. Then sleeps until something changes: the installed package list
   (`/data/system/packages.list`), Hide My Applist's `config.json`,
   `targets.txt`, or the module being disabled. A full check also runs every
   10 minutes of awake time as a backstop. It never wakes the phone.

Root-granted apps still see the folders. SuSFS only hides paths from
processes whose mounts it has undone.

## Status and WebUI

The module description in the manager shows the current state, for example
"✅ Watching 2 app(s) · 52 folders hidden", or what's wrong if SuSFS isn't
usable.

Open the module's WebUI in the KernelSU manager to:

- see the watcher's state, how many folders are hidden, and the SuSFS version
- check now, or start or restart the watcher
- add apps from a searchable list (or by package name) and remove them
- read the log

## Configuration

The WebUI edits `/data/adb/cgroupuidhide/targets.txt`, which holds one package
per line, and you can also edit it by hand. The
default lists Paytm (`net.one97.paytm`) and BHIM (`in.org.npci.upiapp`).
The watcher applies changes within a few seconds, and module updates keep your copy.

Log: `/data/adb/cgroupuidhide/log`. UIDs hidden this boot:
`/data/adb/cgroupuidhide/hidden`.

## Limits

- SuSFS can't remove entries. An app you unhide stays hidden until reboot,
  and disabling or removing the module stops new entries but keeps the
  existing ones until reboot.
- Changes from hiding tools other than Hide My Applist are picked up by the
  10-minute backstop, or right away with **Check now** in the WebUI.
- The entries hide the folders from every non-root app, not only the watched
  ones. Apps don't normally read them; system services aren't affected.

## License

GPL-3.0. See [LICENSE](LICENSE).
