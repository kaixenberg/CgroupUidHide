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
- A SuSFS version with `add_sus_path_loop`

## Configuration

`/data/adb/cgroupuidhide/targets.txt` holds one package per line. The
default lists Paytm (`net.one97.paytm`) and BHIM (`in.org.npci.upiapp`).
The watcher reads it on each check, and updates keep your copy.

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
