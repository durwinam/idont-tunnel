#!/usr/bin/env bash
# IDONT Tunnel - Iran side (no Docker). Reverse MTProto-only tunnel built on rathole (Noise encrypted).
# Foreign side is installed automatically by IDONT-PANEL; this script only prepares the Iran server.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh) install
# Repo: https://github.com/durwinam/idont-tunnel
set -Eeuo pipefail

ITUN_VERSION="1.2.3"
REPO="${ITUN_REPO:-durwinam/idont-tunnel}"
RATHOLE_VERSION="${ITUN_RATHOLE_VERSION:-v0.5.0}"
SCRIPT_URL="${ITUN_SCRIPT_URL:-https://raw.githubusercontent.com/durwinam/idont-tunnel/main/install.sh}"   # CLI self-install / self-update
ROOT="${ITUN_ROOT:-}"                                  # test sandbox prefix (empty in production)
CONF_DIR="$ROOT/etc/idont-tunnel"; BIN_DIR="$ROOT/opt/idont-tunnel"; BIN="$BIN_DIR/rathole"
UNIT="$ROOT/etc/systemd/system/idont-tunnel.service"; WD_SVC="$ROOT/etc/systemd/system/idont-tunnel-watchdog.service"; WD_TIMER="$ROOT/etc/systemd/system/idont-tunnel-watchdog.timer"; SYSCTL="$ROOT/etc/sysctl.d/99-idont-tunnel.conf"
CLI="$ROOT/usr/local/bin/idonttunnel"; CLI_OLD="$ROOT/usr/local/bin/idont-tunnel"
KCFG="$CONF_DIR/client.toml"; KUNIT="$ROOT/etc/systemd/system/idont-tunnel-client.service"; STATE="$CONF_DIR/state.env"; FWD="$CONF_DIR/forwards.list"; CFG="$CONF_DIR/server.toml"
SVC_USER="idont-tunnel"; ASSUME_YES=false; OWN_PORTS=""

log()  { printf '\033[1;36m[idont-tunnel]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }
trap 'die "failed at line $LINENO (command: $BASH_COMMAND)"' ERR

need_root() { [[ -n "$ROOT" || $EUID -eq 0 ]] || die "run as root (sudo -i)"; }
use_systemd() { [[ -z "$ROOT" && -z "${ITUN_SKIP_SYSTEMD:-}" ]] && command -v systemctl >/dev/null 2>&1; }
installed() { [[ -f "$STATE" && -x "$BIN" ]]; }

ask() { # ask VAR "prompt" default
  local __v="$1" __p="$2" __d="${3:-}" __a=""
  if ! $ASSUME_YES && [[ -r /dev/tty ]]; then read -r -p "$__p${__d:+ [$__d]}: " __a </dev/tty || true; fi
  printf -v "$__v" '%s' "${__a:-$__d}"
}
ask_yn() { # ask_yn VAR "prompt" default(y|n) -> VAR=true|false
  local __v="$1" __a=""
  if ! $ASSUME_YES && [[ -r /dev/tty ]]; then read -r -p "$2 [$3]: " __a </dev/tty || true; fi
  __a="${__a:-$3}"; [[ "$__a" =~ ^[Yy] ]] && printf -v "$__v" true || printf -v "$__v" false
}
valid_port() { [[ "$1" =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 )); }
valid_name() { [[ "$1" =~ ^[a-z][a-z0-9_-]{0,30}$ ]]; }
rand_hex() { od -An -tx1 -N"$1" /dev/urandom | tr -d ' \n'; }
b64url() { base64 | tr -d '\n=' | tr '+/' '-_'; }
port_busy() { command -v ss >/dev/null 2>&1 && ss -H -ltn "sport = :$1" 2>/dev/null | grep -q . ; }
taken_port() { [[ " $OWN_PORTS " != *" $1 "* ]] && port_busy "$1"; }   # busy, and not by our own tunnel (reinstall)

load_state() { [[ -f "$STATE" ]] || die "not installed. Run: idonttunnel setup iran"; . "$STATE"; }
save_state() {
  umask 077; mkdir -p "$CONF_DIR"
  printf 'HOST=%q\nTUNNEL_PORT=%q\nTOKEN=%q\nPRIV=%q\nPUB=%q\n' "$HOST" "$TUNNEL_PORT" "$TOKEN" "$PRIV" "$PUB" >"$STATE.tmp"
  mv -f "$STATE.tmp" "$STATE"
}

ensure_deps() {
  local miss=() c
  for c in curl unzip; do command -v "$c" >/dev/null 2>&1 || miss+=("$c"); done
  [[ ${#miss[@]} -eq 0 ]] && return 0
  log "installing missing packages: ${miss[*]}"
  if   command -v apt-get >/dev/null 2>&1; then { apt-get update -qq || warn "apt-get update had errors, trying to install anyway"; } && apt-get install -y -qq "${miss[@]}"
  elif command -v dnf     >/dev/null 2>&1; then dnf install -y -q "${miss[@]}"
  elif command -v yum     >/dev/null 2>&1; then yum install -y -q "${miss[@]}"
  elif command -v apk     >/dev/null 2>&1; then apk add --no-cache "${miss[@]}"
  else die "please install: ${miss[*]}"; fi
}

fetch_rathole() {
  mkdir -p "$BIN_DIR"
  if [[ -n "${ITUN_RATHOLE_BIN:-}" ]]; then      # offline / mirror: use a local binary
    [[ -f "$ITUN_RATHOLE_BIN" ]] || die "ITUN_RATHOLE_BIN not found: $ITUN_RATHOLE_BIN"
    install -m 0755 "$ITUN_RATHOLE_BIN" "$BIN"; return
  fi
  local arch asset url tmp; arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64)  asset="rathole-x86_64-unknown-linux-gnu.zip" ;;
    aarch64|arm64) asset="rathole-aarch64-unknown-linux-musl.zip" ;;
    *) die "unsupported CPU architecture: $arch" ;;
  esac
  ensure_deps
  tmp="$(mktemp -d)"
  local urls=("${ITUN_RATHOLE_URL:-}" "https://github.com/rathole-org/rathole/releases/download/$RATHOLE_VERSION/$asset")
  [[ -n "${ITUN_MIRROR:-}" ]] && urls+=("${ITUN_MIRROR%/}/$RATHOLE_VERSION/$asset")
  for url in "${urls[@]}"; do
    [[ -n "$url" ]] || continue
    log "downloading $url"
    if curl -fL --retry 3 --connect-timeout 15 --speed-limit 1024 --speed-time 30 -o "$tmp/r.zip" "$url"; then
      if [[ -n "${ITUN_RATHOLE_SHA256:-}" ]]; then echo "$ITUN_RATHOLE_SHA256  $tmp/r.zip" | sha256sum -c - >/dev/null || die "checksum mismatch"; fi
      if unzip -oq "$tmp/r.zip" -d "$tmp" && install -m 0755 "$tmp/rathole" "$BIN"; then rm -rf "$tmp"; return 0; fi
    fi
    warn "download failed, trying next source"
  done
  rm -rf "$tmp"; die "could not download rathole. Put the binary on the server and run: ITUN_RATHOLE_BIN=/path/rathole idonttunnel setup iran"
}

gen_keys() {
  local out; out="$("$BIN" --genkey 2>/dev/null)" || die "rathole --genkey failed"
  PRIV="$(printf '%s\n' "$out" | awk '/Private Key/{f=1;next} f&&NF{print;exit}')"
  PUB="$(printf '%s\n' "$out" | awk '/Public Key/{f=1;next} f&&NF{print;exit}')"
  [[ -n "$PRIV" && -n "$PUB" ]] || die "could not parse the generated Noise keypair"
}

detect_host() {
  local h="" u
  for u in https://api.ipify.org https://ifconfig.me https://icanhazip.com; do
    h="$(curl -4fsS --max-time 5 "$u" 2>/dev/null | tr -d '[:space:]')" || true
    [[ "$h" =~ ^[0-9.]+$ ]] && break || h=""
  done
  # IP echo services are often unreachable from Iran: fall back to the public address of the default route
  if [[ -z "$h" ]]; then h="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -1)" || true
    [[ "$h" =~ ^(10\.|127\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.) ]] && h=""; fi
  printf '%s' "$h"
}

render_config() {
  load_state; umask 027
  if [[ -z "$ROOT" ]] && id "$SVC_USER" >/dev/null 2>&1; then chown root:"$SVC_USER" "$CONF_DIR" && chmod 750 "$CONF_DIR"; fi
  { printf '[server]\nbind_addr = "0.0.0.0:%s"\ndefault_token = "%s"\nheartbeat_interval = 30\n\n' "$TUNNEL_PORT" "$TOKEN"
    printf '[server.transport]\ntype = "noise"\n\n[server.transport.tcp]\nnodelay = true\nkeepalive_secs = 20\nkeepalive_interval = 8\n\n[server.transport.noise]\nlocal_private_key = "%s"\n' "$PRIV"
    local name port
    while read -r name port; do [[ -n "${name:-}" ]] || continue
      printf '\n[server.services.%s]\nbind_addr = "0.0.0.0:%s"\nnodelay = true\n' "$name" "$port"
    done <"$FWD"
  } >"$CFG.tmp"
  mv -f "$CFG.tmp" "$CFG"
  [[ -z "$ROOT" ]] && id "$SVC_USER" >/dev/null 2>&1 && chown root:"$SVC_USER" "$CFG" || true
  chmod 640 "$CFG"
}

fw_open() { # fw_open PORT
  [[ -n "$ROOT" || -n "${ITUN_SKIP_FIREWALL:-}" ]] && return 0
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then ufw allow "$1/tcp" >/dev/null || true
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --permanent --add-port="$1/tcp" >/dev/null && firewall-cmd --reload >/dev/null || true
  else warn "no managed firewall found; make sure TCP $1 is open in your provider panel"; fi
}
fw_close() {
  [[ -n "$ROOT" || -n "${ITUN_SKIP_FIREWALL:-}" ]] && return 0
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then ufw delete allow "$1/tcp" >/dev/null 2>&1 || true
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --permanent --remove-port="$1/tcp" >/dev/null 2>&1 && firewall-cmd --reload >/dev/null 2>&1 || true; fi
}

tune_kernel() {
  [[ -n "$ROOT" ]] && return 0
  local cc=""; modprobe tcp_bbr >/dev/null 2>&1 || true; grep -qw bbr /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null && cc="bbr"
  { echo "net.core.default_qdisc = fq"; [[ -n "$cc" ]] && echo "net.ipv4.tcp_congestion_control = bbr"
    echo "net.core.rmem_max = 67108864"; echo "net.core.wmem_max = 67108864"
    echo "net.ipv4.tcp_rmem = 4096 131072 33554432"; echo "net.ipv4.tcp_wmem = 4096 65536 33554432"
    echo "net.ipv4.tcp_slow_start_after_idle = 0"; echo "net.ipv4.tcp_mtu_probing = 1"
    echo "net.core.somaxconn = 4096"; echo "net.core.netdev_max_backlog = 16384"
    echo "net.core.rmem_default = 262144"; echo "net.core.wmem_default = 262144"
    echo "net.ipv4.tcp_notsent_lowat = 131072"; echo "net.ipv4.tcp_window_scaling = 1"; echo "net.ipv4.tcp_sack = 1"
    echo "net.ipv4.tcp_max_syn_backlog = 8192"; echo "net.ipv4.ip_local_port_range = 10240 65535"; echo "net.ipv4.tcp_fin_timeout = 30"
    echo "net.ipv4.tcp_keepalive_time = 300"; echo "net.ipv4.tcp_keepalive_intvl = 30"; echo "net.ipv4.tcp_keepalive_probes = 5"; } >"$SYSCTL"
  sysctl -q -p "$SYSCTL" >/dev/null 2>&1 || warn "could not apply kernel tuning (non-fatal)"
}

write_unit() {
  mkdir -p "$(dirname "$UNIT")"
  cat >"$UNIT" <<UNITEOF
[Unit]
Description=IDONT Tunnel (Iran side)
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
User=$SVC_USER
Group=$SVC_USER
ExecStart=$BIN $CFG
Restart=always
RestartSec=2
LimitNOFILE=1048576
TasksMax=infinity
OOMScoreAdjust=-500
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ProtectKernelTunables=true
ProtectControlGroups=true

[Install]
WantedBy=multi-user.target
UNITEOF
}

setup_watchdog() {
  use_systemd || return 0
  cat >"$WD_SVC" <<WDEOF
[Unit]
Description=IDONT Tunnel watchdog

[Service]
Type=oneshot
ExecStart=$CLI watchdog
WDEOF
  cat >"$WD_TIMER" <<WDEOF
[Unit]
Description=IDONT Tunnel watchdog timer

[Timer]
OnBootSec=60
OnUnitActiveSec=45
AccuracySec=5

[Install]
WantedBy=timers.target
WDEOF
  systemctl daemon-reload; systemctl enable --now idont-tunnel-watchdog.timer >/dev/null 2>&1 || warn "could not enable the watchdog timer"
}
remove_watchdog() {
  use_systemd && systemctl disable --now idont-tunnel-watchdog.timer >/dev/null 2>&1 || true
  rm -f "$WD_SVC" "$WD_TIMER"
}
# Self-healing: restart the tunnel when it is down, but never more than once per 2 minutes.
cmd_watchdog() { load_state; use_systemd || return 0
  local last=0 now; now="$(date +%s)"; [[ -f "$CONF_DIR/.wd_last" ]] && last="$(cat "$CONF_DIR/.wd_last" 2>/dev/null || echo 0)"
  if systemctl is-active --quiet idont-tunnel && port_busy "$TUNNEL_PORT"; then return 0; fi
  (( now - last >= 120 )) || return 0
  echo "$now" >"$CONF_DIR/.wd_last"; log "watchdog: tunnel is down, restarting"; systemctl restart idont-tunnel; }

svc_restart() { use_systemd || return 0; systemctl daemon-reload; if [[ -f "$KCFG" && ! -f "$STATE" ]]; then systemctl restart idont-tunnel-client; return; fi; systemctl enable --now idont-tunnel >/dev/null 2>&1 || true; systemctl restart idont-tunnel; }

make_link() { load_state
  printf 'idont-tunnel://v1/%s' "$(printf '{"v":1,"engine":"rathole","host":"%s","port":%s,"token":"%s","pubkey":"%s","forwards":"%s"}' "$HOST" "$TUNNEL_PORT" "$TOKEN" "$PUB" "$(awk '{printf "%s%s:%s",s,$2,$1; s=" "}' "$FWD")" | b64url)"; }

print_summary() { load_state
  echo; log "Tunnel is ready. Paste this link into IDONT-PANEL > Proxy > Tunnel:"
  echo; printf '  \033[1;32m%s\033[0m\n\n' "$(make_link)"
  log "Iran address: $HOST   tunnel port: $TUNNEL_PORT   forwards: $(awk '{printf "%s:%s ",$1,$2}' "$FWD")"
  log "Keep this link secret. Show it again with: idonttunnel link"; }

install_cli() {
  local src="${BASH_SOURCE[0]:-}"; mkdir -p "$(dirname "$CLI")"
  if [[ -n "$src" && -f "$src" && "$src" != /dev/* && "$src" != /proc/* ]]; then cat "$src" >"$CLI.tmp" && mv -f "$CLI.tmp" "$CLI"
  elif [[ -n "$SCRIPT_URL" ]] && curl -fsSL "$SCRIPT_URL" -o "$CLI.tmp"; then mv -f "$CLI.tmp" "$CLI"
  else warn "could not install the 'idont-tunnel' command (set ITUN_SCRIPT_URL); re-run the script by URL to manage the tunnel"; return 0; fi
  chmod 0755 "$CLI"; link_cli; }
link_cli() { ln -sfn idonttunnel "$CLI_OLD"; [[ -n "$ROOT" ]] || ln -sfn "$CLI" /usr/bin/idonttunnel 2>/dev/null || true; }

parse_forward() { # "PORT" or "PORT:NAME" -> sets F_PORT F_NAME
  F_PORT="${1%%:*}"; F_NAME=""; [[ "$1" == *:* ]] && F_NAME="${1#*:}"
  valid_port "$F_PORT" || die "invalid forward port: $1"; [[ -n "$F_NAME" ]] || F_NAME="fwd-$F_PORT"
  valid_name "$F_NAME" || die "invalid forward name '$F_NAME' (use a-z, 0-9, - _)"; }

add_forward_entry() { # PORT NAME
  load_state; [[ "$1" != "$TUNNEL_PORT" ]] || die "forward port must differ from the tunnel port"
  grep -qE "^[^ ]+ $1\$" "$FWD" 2>/dev/null && die "forward port $1 already exists"
  grep -qE "^$2 " "$FWD" 2>/dev/null && die "forward name $2 already exists"
  taken_port "$1" && die "port $1 is already in use on this server"
  echo "$2 $1" >>"$FWD"; fw_open "$1"; }

cmd_install() {
  need_root; [[ ! -f "$KCFG" ]] || die "this server is set up as kharej; run: idonttunnel uninstall --purge"
  local host="" tport="" fwds=() reinstall=false tune="" wd=""
  while [[ $# -gt 0 ]]; do case "$1" in
    --host) host="$2"; shift 2;; --tunnel-port) tport="$2"; shift 2;; --forward) fwds+=("$2"); shift 2;;
    --yes|-y) ASSUME_YES=true; shift;; --reinstall) reinstall=true; shift;; --no-tune) tune=false; shift;; --no-watchdog) wd=false; shift;; *) die "unknown option: $1";; esac; done
  if installed && ! $reinstall; then log "already installed (use --reinstall to regenerate secrets)"; print_summary; return; fi
  local old_ports=""
  if installed; then old_ports="$( . "$STATE"; echo "$TUNNEL_PORT"; awk '{print $2}' "$FWD" 2>/dev/null || true )"; OWN_PORTS="$(echo $old_ports)"; fi
  command -v od >/dev/null && command -v base64 >/dev/null || die "coreutils od/base64 are required"
  [[ -n "$host" ]] || { host="$(detect_host)"; ask host "Public IP or domain of this Iran server" "$host"; }
  [[ -n "$host" && "$host" =~ ^[A-Za-z0-9.-]+$ ]] || die "a valid public IP/domain is required (--host)"
  [[ -n "$tport" ]] || ask tport "Tunnel port (foreign server connects to this port)" "$((20000 + RANDOM % 20000))"
  valid_port "$tport" || die "invalid tunnel port"; taken_port "$tport" && die "port $tport is already in use"
  if [[ ${#fwds[@]} -eq 0 ]]; then local f; ask f "Forward port (users connect to this port; e.g. 443)" "443"
    if $ASSUME_YES && taken_port "$f"; then local alt; for alt in 8443 2053 2083 2087 2096; do taken_port "$alt" || { warn "port $f is busy, using $alt"; f="$alt"; break; }; done; fi
    fwds+=("$f"); fi
  [[ -n "$tune" ]] || ask_yn tune "Apply network tuning for speed (BBR, larger buffers)?" y
  [[ -n "$wd" ]] || ask_yn wd "Enable auto-heal watchdog (restarts the tunnel if it goes down)?" y
  # validate every forward before writing anything, so a bad value cannot leave a half-installed state
  local x seen_p=" " seen_n=" "
  for x in "${fwds[@]}"; do parse_forward "$x"
    [[ "$F_PORT" != "$tport" ]] || die "forward port must differ from the tunnel port"
    [[ "$seen_p" != *" $F_PORT "* && "$seen_n" != *" $F_NAME "* ]] || die "duplicate forward: $x"
    taken_port "$F_PORT" && die "port $F_PORT is already in use on this server"
    seen_p+="$F_PORT "; seen_n+="$F_NAME "; done
  mkdir -p "$CONF_DIR"; fetch_rathole; gen_keys
  for x in $old_ports; do fw_close "$x"; done
  HOST="$host"; TUNNEL_PORT="$tport"; TOKEN="$(rand_hex 24)"; save_state; : >"$FWD"
  for x in "${fwds[@]}"; do parse_forward "$x"; add_forward_entry "$F_PORT" "$F_NAME"; done
  if [[ -z "$ROOT" ]]; then id "$SVC_USER" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$SVC_USER"; fi
  fw_open "$tport"; render_config; write_unit; $tune && tune_kernel; install_cli; svc_restart; if $wd; then setup_watchdog; else remove_watchdog; fi
  if use_systemd; then sleep 1; systemctl is-active --quiet idont-tunnel || die "service failed to start: journalctl -u idont-tunnel -n 30"; fi
  print_summary; }

cmd_add_forward() { need_root; installed || die "not installed"; [[ $# -ge 1 ]] || die "usage: idont-tunnel add-forward PORT[:NAME]"
  parse_forward "$1"; add_forward_entry "$F_PORT" "$F_NAME"; render_config; svc_restart; log "forward added: $F_NAME -> port $F_PORT"; }

cmd_remove_forward() { need_root; installed || die "not installed"; [[ $# -ge 1 ]] || die "usage: idont-tunnel remove-forward PORT|NAME"
  local line port; line="$(awk -v k="$1" '$1==k||$2==k{print;exit}' "$FWD")"; [[ -n "$line" ]] || die "no such forward: $1"
  [[ "$(wc -l <"$FWD")" -gt 1 ]] || die "cannot remove the last forward (uninstall instead)"
  port="${line##* }"; grep -vxF "$line" "$FWD" >"$FWD.tmp"; mv -f "$FWD.tmp" "$FWD"; fw_close "$port"; render_config; svc_restart; log "forward removed: $line"; }

fwd_listening() { port_busy "$1" && echo true || echo false; }
cmd_status() { if is_kharej; then local a=unknown; use_systemd && a="$(systemctl is-active idont-tunnel-client || true)"
    echo "idont-tunnel $ITUN_VERSION | kharej | service: $a"; return 0; fi
  load_state; local active="unknown" listening=false connected=false n p
  use_systemd && { systemctl is-active --quiet idont-tunnel && active="active" || active="inactive"; }
  port_busy "$TUNNEL_PORT" && listening=true
  while read -r n p; do [[ -n "${p:-}" ]] && port_busy "$p" && connected=true; done <"$FWD"
  if [[ "${1:-}" == "--json" ]]; then
    local list="" sep=""; while read -r n p; do [[ -n "${p:-}" ]] || continue
      list="$list$sep{\"name\":\"$n\",\"port\":$p,\"listening\":$(fwd_listening "$p")}"; sep=","; done <"$FWD"
    printf '{"version":"%s","service":"%s","tunnel_port":%s,"listening":%s,"client_connected":%s,"host":"%s","forwards":[%s]}\n' "$ITUN_VERSION" "$active" "$TUNNEL_PORT" "$listening" "$connected" "$HOST" "$list"
  else
    echo "idont-tunnel $ITUN_VERSION | service: $active | host: $HOST | tunnel port: $TUNNEL_PORT (listening: $listening)"
    echo "foreign node connected: $connected"
    while read -r n p; do [[ -n "${p:-}" ]] && echo "  forward $n -> $p (listening: $(fwd_listening "$p"))"; done <"$FWD"
  fi; }

# Health report. rathole opens a forward port only after the foreign client authenticated,
# so "forward port listening" is the signal that the foreign node is connected.
cmd_doctor() { if is_kharej; then cmd_status; cmd_logs 15; return; fi; load_state; local bad=0 n p any=false
  ok()   { printf '  \033[1;32m[ OK ]\033[0m %s\n' "$*"; }
  fail() { printf '  \033[1;31m[FAIL]\033[0m %s\n' "$*"; bad=$((bad+1)); }
  hint() { printf '  \033[1;33m[ .. ]\033[0m %s\n' "$*"; }
  log "running checks"
  if [[ -x "$BIN" ]] && "$BIN" --version >/dev/null 2>&1; then ok "rathole binary: $("$BIN" --version 2>/dev/null | head -1)"; else fail "rathole binary missing or not runnable (run: idonttunnel update-core)"; fi
  if use_systemd; then systemctl is-active --quiet idont-tunnel-watchdog.timer && ok "watchdog is running" || hint "watchdog is off (re-run install without --no-watchdog)"; fi
  [[ -f "$CFG" ]] && ok "config present: $CFG" || fail "config missing (run: idonttunnel restart)"
  if use_systemd; then systemctl is-active --quiet idont-tunnel && ok "service is active" || fail "service is not active (journalctl -u idont-tunnel -n 30)"; fi
  port_busy "$TUNNEL_PORT" && ok "tunnel port $TUNNEL_PORT is listening" || fail "tunnel port $TUNNEL_PORT is NOT listening"
  while read -r n p; do [[ -n "${p:-}" ]] || continue
    if port_busy "$p"; then ok "forward $n ($p) is open - foreign node connected"; any=true
    else hint "forward $n ($p) not open yet - waiting for the foreign node to connect"; fi
  done <"$FWD"
  $any || hint "no forward is open: make sure the panel has this tunnel link and TCP $TUNNEL_PORT is reachable from the foreign server"
  if use_systemd; then local errs; errs="$(journalctl -u idont-tunnel -n 30 --no-pager 2>/dev/null | grep -iE 'error|fail|denied' | tail -3 || true)"
    [[ -z "$errs" ]] || { hint "recent log warnings:"; printf '%s\n' "$errs" | sed 's/^/        /'; }; fi
  if [[ $bad -eq 0 ]]; then log "all critical checks passed"; else warn "$bad problem(s) found"; trap - ERR; exit 1; fi; }

cmd_logs() { use_systemd || die "systemd is not available"
  if [[ "${1:-}" == "-f" ]]; then journalctl -u "$(svc_name)" -f; else journalctl -u "$(svc_name)" -n "${1:-80}" --no-pager; fi; }

b64url_decode() { local x="$1"; x="$(printf '%s' "$x" | tr '_-' '/+')"; while (( ${#x} % 4 )); do x="$x="; done; printf '%s' "$x" | base64 -d 2>/dev/null; }
json_field() { printf '%s' "$1" | sed -n "s/.*\"$2\":\"\{0,1\}\([^\",}]*\)\"\{0,1\}.*/\1/p"; }

# Prints the rathole client config for the FOREIGN server (the panel/node normally does this for you).
cmd_client_config() { local link="" svcs=() arg
  while [[ $# -gt 0 ]]; do case "$1" in --link) link="$2"; shift 2;; --service) svcs+=("$2"); shift 2;; *) die "unknown option: $1";; esac; done
  [[ -n "$link" ]] || { load_state; link="$(make_link)"; }
  [[ "$link" == idont-tunnel://v1/* ]] || die "invalid tunnel link"
  local j host port token pub; j="$(b64url_decode "${link#idont-tunnel://v1/}")" || die "cannot decode link"
  host="$(json_field "$j" host)"; port="$(json_field "$j" port)"; token="$(json_field "$j" token)"; pub="$(json_field "$j" pubkey)"
  [[ -n "$host" && -n "$port" && -n "$token" && -n "$pub" ]] || die "link is incomplete"
  if [[ ${#svcs[@]} -eq 0 ]] && [[ -f "$FWD" ]]; then while read -r n p; do [[ -n "${p:-}" ]] && svcs+=("$n=127.0.0.1:$p"); done <"$FWD"; fi
  printf '[client]\nremote_addr = "%s:%s"\ndefault_token = "%s"\nheartbeat_timeout = 40\nretry_interval = 1\n\n[client.transport]\ntype = "noise"\n\n[client.transport.noise]\nremote_public_key = "%s"\n' "$host" "$port" "$token" "$pub"
  for arg in "${svcs[@]}"; do local name="${arg%%=*}" local_addr="${arg#*=}"; [[ "$local_addr" =~ ^[0-9]+$ ]] && local_addr="127.0.0.1:$local_addr"
    valid_name "$name" || die "invalid service name: $name"
    printf '\n[client.services.%s]\nlocal_addr = "%s"\nnodelay = true\n' "$name" "$local_addr"; done; }

cmd_self_update() { need_root; local tmp new; find_latest
  [[ -n "$L_VER" ]] || die "could not reach GitHub to check for updates"
  ver_gt "$L_VER" "$ITUN_VERSION" || { log "already up to date ($ITUN_VERSION)"; return 0; }
  tmp="$(mktemp)"
  curl -fsSL --retry 3 --connect-timeout 15 "$L_URL" -o "$tmp" || { rm -f "$tmp"; die "could not download $L_URL"; }
  bash -n "$tmp" || { rm -f "$tmp"; die "downloaded script failed validation"; }
  new="$(script_version <"$tmp")"; [[ -n "$new" ]] || { rm -f "$tmp"; die "not an idont-tunnel script"; }
  mkdir -p "$(dirname "$CLI")"; install -m 0755 "$tmp" "$CLI.tmp"; mv -f "$CLI.tmp" "$CLI"; rm -f "$tmp"; link_cli
  log "updated: $ITUN_VERSION -> $new"; }

cmd_menu() { need_root; local c x notice; notice="$(update_notice)"
  while true; do
    printf '\n\033[1;36m  IDONT Tunnel %s\033[0m\n%s\n' "$ITUN_VERSION" "$notice"
    printf '   1) Setup Iran       2) Setup kharej\n   3) Status           4) Health check\n   5) Show link        6) Add forward\n   7) Remove forward   8) Logs\n   9) Restart         10) Update\n  11) Update rathole  12) Optimize\n  13) Uninstall        0) Exit\n'
    read -r -p "  > " c </dev/tty || return 0
    case "$c" in
      1) (cmd_install) || true;; 2) (cmd_setup_kharej) || true;; 3) (cmd_status) || true;; 4) (cmd_doctor) || true;;
      5) (make_link; echo) || true;;
      6) read -r -p "  PORT[:NAME]: " x </dev/tty; (cmd_add_forward "$x") || true;;
      7) read -r -p "  PORT or NAME: " x </dev/tty; (cmd_remove_forward "$x") || true;;
      8) (cmd_logs 40) || true;; 9) (svc_restart) || true;;
      10) if (cmd_self_update); then [[ -x "$CLI" ]] && exec "$CLI" menu; fi;;
      11) (cmd_update) || true;; 12) (cmd_optimize) || true;;
      13) read -r -p "  Type YES to uninstall: " x </dev/tty; [[ "$x" == "YES" ]] && { (cmd_uninstall) || true; return 0; };;
      0|q|"") return 0;; esac
  done; }

# Apply the latest tuning and service settings to an existing install; link and secrets stay the same.
cmd_optimize() { need_root; if is_kharej; then tune_kernel; install_cli; svc_restart; log "optimization applied"; return; fi
  installed || die "not installed"
  tune_kernel; render_config; write_unit; install_cli; svc_restart; log "optimization applied"; }

is_kharej() { [[ -f "$KCFG" && ! -f "$STATE" ]]; }
svc_name() { is_kharej && echo idont-tunnel-client || echo idont-tunnel; }

cmd_setup_kharej() { need_root; local link="" fwds=() x
  while [[ $# -gt 0 ]]; do case "$1" in --link) link="$2"; shift 2;; --forward) fwds+=("$2"); shift 2;; --yes|-y) ASSUME_YES=true; shift;; *) die "unknown option: $1";; esac; done
  [[ ! -f "$STATE" ]] || die "this server is set up as iran; uninstall --purge first"
  [[ -n "$link" ]] || ask link "Tunnel link from the Iran server"
  [[ "$link" == idont-tunnel://v1/* ]] || die "invalid tunnel link"
  if [[ ${#fwds[@]} -eq 0 ]]; then x="$(json_field "$(b64url_decode "${link#idont-tunnel://v1/}")" forwards)"; [[ -z "$x" ]] || { read -r -a fwds <<<"$x"; log "forwards from link: $x"; }; fi
  if [[ ${#fwds[@]} -eq 0 ]]; then ask x "Forward port(s) on the Iran server, space separated (PORT or PORT:NAME, same as there)" "443"; read -r -a fwds <<<"$x"; fi
  local svcs=() target
  for x in "${fwds[@]}"; do parse_forward "$x"; ask target "Local address on THIS server for $F_NAME" "127.0.0.1:$F_PORT"; svcs+=(--service "$F_NAME=$target"); done
  local conf; conf="$(cmd_client_config --link "$link" "${svcs[@]}")"
  mkdir -p "$CONF_DIR"; fetch_rathole
  ( umask 027; printf '%s\n' "$conf" >"$KCFG" )
  if [[ -z "$ROOT" ]]; then id "$SVC_USER" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$SVC_USER"
    chown root:"$SVC_USER" "$CONF_DIR" "$KCFG"; chmod 750 "$CONF_DIR"; fi
  write_unit; sed -e "s|^ExecStart=.*|ExecStart=$BIN $KCFG|" -e 's|(Iran side)|(kharej side)|' "$UNIT" >"$KUNIT"; rm -f "$UNIT"
  tune_kernel; install_cli
  if use_systemd; then systemctl daemon-reload; systemctl enable idont-tunnel-client >/dev/null 2>&1; systemctl restart idont-tunnel-client; sleep 1
    systemctl is-active --quiet idont-tunnel-client || die "service failed to start: journalctl -u idont-tunnel-client -n 30"
    local i; for i in 1 2 3 4 5 6 7 8 9 10; do
      if journalctl -u idont-tunnel-client --since "-20s" --no-pager 2>/dev/null | grep "Control channel established" >/dev/null; then log "tunnel is connected to the Iran server"; return 0; fi; sleep 1; done
    warn "service is running but the tunnel is not connected yet. Check the link and that the Iran tunnel port is open: idonttunnel logs"; return 0; fi
  log "kharej side is configured. Check with: idonttunnel status"; }

cmd_wizard() { need_root; install_cli
  if [[ -f "$STATE" || -f "$KCFG" ]]; then cmd_menu; return; fi
  log "idonttunnel command installed. What is this server?"
  printf '   1) Iran    (create the tunnel)\n   2) Kharej  (connect with the Iran link)\n   0) Later   (run: sudo idonttunnel)\n'
  local r=""; ask r "Choose" ""
  case "$r" in 1) cmd_install;; 2) cmd_setup_kharej;; *) log "run 'sudo idonttunnel' whenever you are ready";; esac; }

ver_gt() { [[ "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$1" ]]; }
script_version() { sed -n 's/^ITUN_VERSION="\([0-9.]*\)".*/\1/p' | head -1; }
# Sets L_VER / L_URL to the newest of: latest release tag, version on the main branch.
find_latest() { local tag main
  tag="$(curl -fsSL --max-time "${1:-15}" "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)" || true
  main="$(curl -fsSL --max-time "${1:-15}" "$SCRIPT_URL" 2>/dev/null | script_version)" || true
  L_VER="$main"; L_URL="$SCRIPT_URL"
  if [[ "$tag" =~ ^v?[0-9]+(\.[0-9]+)*$ ]] && { [[ -z "$main" ]] || ver_gt "${tag#v}" "$main"; }; then
    L_VER="${tag#v}"; L_URL="https://raw.githubusercontent.com/$REPO/$tag/install.sh"; fi; }
update_notice() { find_latest 4
  if [[ -z "$L_VER" ]]; then echo "  (could not check for updates)"
  elif ver_gt "$L_VER" "$ITUN_VERSION"; then printf '  \033[1;33mNew version %s is available. Run: sudo idonttunnel update\033[0m\n' "$L_VER"
  else echo "  up to date"; fi; }

cmd_update() { need_root; installed || is_kharej || die "not installed"; fetch_rathole; svc_restart; log "rathole updated: $("$BIN" --version 2>/dev/null || true)"; }

cmd_uninstall() { need_root; local purge=false; [[ "${1:-}" == "--purge" ]] && purge=true
  if [[ -f "$STATE" ]]; then . "$STATE"; fw_close "$TUNNEL_PORT"; local n p; while read -r n p; do [[ -n "${p:-}" ]] && fw_close "$p"; done <"$FWD" 2>/dev/null || true; fi
  if use_systemd; then systemctl disable --now idont-tunnel >/dev/null 2>&1 || true; fi
  remove_watchdog; use_systemd && systemctl disable --now idont-tunnel-client >/dev/null 2>&1 || true
  [[ -n "$ROOT" ]] || rm -f /usr/bin/idonttunnel; rm -f "$UNIT" "$KUNIT" "$SYSCTL" "$CLI" "$CLI_OLD"; rm -rf "$BIN_DIR"; use_systemd && systemctl daemon-reload || true
  $purge && rm -rf "$CONF_DIR" || log "config kept in $CONF_DIR (use --purge to delete)"
  log "uninstalled"; }

usage() { cat <<USAGE
IDONT Tunnel (Iran side) $ITUN_VERSION
  install [--host H] [--tunnel-port N] [--forward PORT[:NAME]]... [--yes] [--reinstall] [--no-tune] [--no-watchdog]
  add-forward PORT[:NAME]    remove-forward PORT|NAME    link    status [--json]    doctor
  logs [N|-f]    restart    update (idonttunnel)    update-core (rathole)    check-update
  setup iran [install options]    setup kharej [--link L] [--forward PORT[:NAME]]...    uninstall [--purge]
  client-config [--link L] [--service NAME=PORT]...   (rathole client config for the foreign server)
  menu    version    optimize (re-apply speed/stability settings)
USAGE
}

case "${1:-}" in
  install)        shift; if [[ $# -eq 0 && -r /dev/tty ]]; then cmd_wizard; else cmd_install "$@"; fi;;
  add-forward)    shift; cmd_add_forward "$@";;
  remove-forward) shift; cmd_remove_forward "$@";;
  link)           need_root; make_link; echo;;
  status)         shift; cmd_status "$@";;
  restart)        need_root; svc_restart;;
  doctor)         cmd_doctor;;
  watchdog)       cmd_watchdog;;
  logs)           shift; cmd_logs "$@";;
  client-config)  shift; cmd_client_config "$@";;
  update|self-update) cmd_self_update;;
  check-update)   update_notice;;
  setup)          case "${2:-}" in iran) shift 2; cmd_install "$@";; kharej) shift 2; cmd_setup_kharej "$@";; *) usage; exit 1;; esac;;
  menu)           cmd_menu;;
  version|--version|-v) echo "idont-tunnel $ITUN_VERSION";;
  update-core)    cmd_update;;
  optimize)       cmd_optimize;;
  uninstall)      shift; cmd_uninstall "$@";;
  -h|--help|help) usage;;
  "")             if [[ -r /dev/tty ]]; then cmd_wizard; else usage; fi;;
  *)              usage; exit 1;;
esac
