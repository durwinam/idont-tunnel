# Changelog

## 1.2.2
- Menu with Setup Iran / Setup kharej, and `idonttunnel` command (`idont-tunnel` still works).
- `idonttunnel update` follows the repo version and latest release tag. rathole update is now `update-core`.
- Fix: reinstall while running, half-installed state on bad forward, watchdog not removed.
- Stronger tuning, `optimize` command, better install behaviour on Iran servers.

## 1.2.1
- Fix: download no longer leaks a RETURN trap that broke later steps under `set -u`.
- Fix: /etc/idont-tunnel is now readable by the service user (service could not read its config).
- Fix: the `idont-tunnel` command is never copied from a pipe (could be truncated).

## 1.2.0
- Auto-heal watchdog (systemd timer, rate-limited restarts) and `watchdog` command.
- Stronger network tuning (MTU probing, backlog, default buffers) plus TCP keep-alive/nodelay on the tunnel.
- Two optional install questions: network tuning and watchdog (`--no-tune`, `--no-watchdog`).

## 1.1.0
- Added `doctor` (health check), `logs`, `client-config`, `self-update`, `menu`, `version`.
- `status` now reports whether the foreign node is connected (`client_connected`, per-forward `listening`).
- Script is wired to https://github.com/durwinam/idont-tunnel.

## 1.0.0
- First release: Iran-side reverse MTProto tunnel (rathole + Noise), systemd, no Docker.
