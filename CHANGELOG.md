# Changelog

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
