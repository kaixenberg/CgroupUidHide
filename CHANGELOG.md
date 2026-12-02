# Changelog

## v3.1

- Fix: v3 found none of the watched apps when started from the installer,
  because `cmd` returns nothing when its stdin is the event FIFO. The check
  and every `cmd` call now read from `/dev/null`.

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
