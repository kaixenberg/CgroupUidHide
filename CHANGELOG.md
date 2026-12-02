# Changelog

## v3.4

- Fix: a watcher started from the KernelSU manager (its installer or the
  WebUI's **Restart watcher**) stayed in the manager app's cgroup, so Android
  froze it as soon as the manager went to the background, and would kill it
  with the app. The watcher now moves itself to the root cgroups first.
- A new watcher now force-kills the old one and its inotifyd (a frozen
  process never runs a TERM handler), and removes stale event FIFOs.

## v3.3

- Fix: hidden folders became visible again after their app restarted or a
  soft reboot. Android deletes a `uid_N` folder when its app's last process
  dies and creates a new one on the next start. The SuSFS LKM
  (susfs4ksu-for-lkm) keeps each rule on the inode it first found and stops
  retrying unresolved rules after 2 minutes, so new folders weren't hidden.
  The watcher now watches `/sys/fs/cgroup/apps` and re-registers a hidden
  UID's rule (`del`/`add` on `/proc/susfs_path`) the moment its folder is
  created. With built-in SuSFS it flags the new folder with `add_sus_path`.
  Every full check also refreshes all hidden folders.
- WebUI: **Restart watcher** starts it fully detached and waits until the new
  watcher reports in, instead of looking like nothing happened.
- WebUI: the app picker lists each package once, not once per user.
- `module.prop` keeps mode 644 when the status is written.

## v3.2

- Fix: v3 and v3.1 found none of the watched apps. `cmd` hands its stdout to
  system_server, which SELinux doesn't allow to write to a file under
  `/data/adb`, so the package list came back empty. It's now piped.

## v3.1

- `cmd`, the checks and `inotifyd` read stdin from `/dev/null`. (This didn't
  fix the empty package list; see v3.2.)

## v3

- Event-driven watcher: no more polling every 5 s. It sleeps until the
  installed package list, Hide My Applist's config, the watched apps or the
  module state change (busybox `inotifyd`), with a full check every 10 minutes
  as a backstop.
- Hides by UID up front: every package a watched app can't see gets its entry
  before its cgroup folder exists. SuSFS re-applies `sus_path_loop` entries
  by path each time zygote starts an app, so a hidden app started later is
  covered with no delay. Tested on HyperOS: a hidden app started 3 s before
  Paytm stayed hidden, while one without an entry made Paytm close.

## v2

- Install stops with a clear message unless SuSFS is usable: `ksu_susfs`
  present, the kernel reports `CONFIG_KSU_SUSFS_SUS_PATH`, and the CLI has
  `add_sus_path_loop`.
- The watcher checks the same at boot and keeps waiting for SuSFS if it loads
  late, instead of failing on every folder.
- The module description shows live status, for example
  "✅ Watching 2 app(s) · 52 folders hidden".
- New Material You WebUI: status, check now, start or restart the watcher,
  add or remove watched apps from an app list with search, and the log.
- Changes to the watched apps are applied within 5 s.

## v1

- First release. A watcher hides `/sys/fs/cgroup/apps/uid_N` folders with
  SuSFS `sus_path_loop` for every app UID that a listed app can't see
  (hidden apps, and apps uninstalled since boot).
- Default targets: Paytm and BHIM, both using the Protectt.ai SDK.
- Starts right away on install; no reboot needed.
