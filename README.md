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
2. Every `uid_N` folder in that user's app range whose UID has no visible
   package gets a SuSFS `sus_path_loop` entry. SuSFS then hides it from app
   processes when zygote spawns them.
3. Runs again when the set of `uid_N` folders changes (checked every 5 s), and
   in full every 2 minutes.

Root-granted apps still see the folders. SuSFS only hides paths from
processes whose mounts it has undone.

## Requirements

- KernelSU (or a fork) with SuSFS, and `ksu_susfs` at `/data/adb/ksu/bin`
- `CONFIG_KSU_SUSFS_SUS_PATH` in the kernel, and a `ksu_susfs` with
  `add_sus_path_loop`. The installer checks both and stops if either is
  missing.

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
The watcher applies changes within 5 s, and module updates keep your copy.

Log: `/data/adb/cgroupuidhide/log`. UIDs hidden this boot:
`/data/adb/cgroupuidhide/hidden`.

## Limits

- SuSFS can't remove entries. An app you unhide stays hidden until reboot,
  and disabling or removing the module stops new entries but keeps the
  existing ones until reboot.
- An app's folder that appears just before a target launches can be visible
  for up to 5 s.

## License

GPL-3.0. See [LICENSE](LICENSE).
