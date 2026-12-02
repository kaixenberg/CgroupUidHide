# Changelog

## v1

- First release. A watcher hides `/sys/fs/cgroup/apps/uid_N` folders with
  SuSFS `sus_path_loop` for every app UID that a listed app can't see
  (hidden apps, and apps uninstalled since boot).
- Default targets: Paytm and BHIM, both using the Protectt.ai SDK.
- Starts right away on install; no reboot needed.
