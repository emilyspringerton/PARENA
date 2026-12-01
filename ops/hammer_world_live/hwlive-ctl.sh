#!/usr/bin/env bash
# Hammer World Live, step 3 (IFC-003): the one command Iduna's back office may run on the box.
#
# Installed as /usr/local/sbin/hwlive-ctl and bound to Iduna's SSH key as a forced command in root's authorized_keys:
#   restrict,command="/usr/local/sbin/hwlive-ctl" ssh-ed25519 AAAA... iduna-hwlive
# so that key can do exactly these verbs and nothing else (SSH_ORIGINAL_COMMAND is the verb; anything else is refused):
#
#   status      one JSON line: {"stream":"active|inactive|failed|...","gui":...,"display":...,"relay":...,
#                               "key_set":true|false,"key_hint":"…abcd","since":"<ActiveEnterTimestamp of the stream>"}
#   start       start hwlive-stream (and the display + GUI it needs); refused with no key
#   stop        stop hwlive-stream
#   set-key     read TWITCH_STREAM_KEY from stdin (one line), write /etc/hwlive/twitch.env root:hwlive 0640
#   clear-key   remove twitch.env (and stop the stream: it cannot run without one)
#
# The key is never printed: status shows only its last four characters. Run by hand as root to test:
#   SSH_ORIGINAL_COMMAND=status hwlive-ctl
set -euo pipefail
umask 027
ENV="${HWLIVE_ENV:-/etc/hwlive/twitch.env}"   # override only for tests; sshd's restrict gives the forced command no client env
DIR="$(dirname "$ENV")"
verb="${SSH_ORIGINAL_COMMAND:-${1:-}}"

state() { systemctl is-active "$1" 2>/dev/null || true; }

key_value() { [ -f "$ENV" ] && sed -n 's/^TWITCH_STREAM_KEY=//p' "$ENV" | head -n1 || true; }

json_status() {
  local k hint="" set=false since
  k="$(key_value)"
  if [ -n "$k" ]; then set=true; hint="…${k: -4}"; fi
  since="$(systemctl show -p ActiveEnterTimestamp --value hwlive-stream 2>/dev/null || true)"
  printf '{"stream":"%s","gui":"%s","display":"%s","relay":"%s","key_set":%s,"key_hint":"%s","since":"%s"}\n' \
    "$(state hwlive-stream)" "$(state hwlive-gui)" "$(state hwlive-display)" "$(state hwlive-relay)" "$set" "$hint" "$since"
}

case "$verb" in
  status)
    json_status ;;
  start)
    [ -n "$(key_value)" ] || { echo "no stream key set" >&2; exit 2; }
    systemctl start hwlive-display hwlive-gui
    systemctl start hwlive-stream
    sleep 2
    json_status ;;
  stop)
    systemctl stop hwlive-stream
    json_status ;;
  set-key)
    IFS= read -r key || true
    key="${key%$'\r'}"
    # Twitch keys are live_<digits>_<alnum>; accept the safe character set only, so the env file cannot be broken out of
    [[ "$key" =~ ^[A-Za-z0-9_-]{8,128}$ ]] || { echo "refused: a stream key is 8-128 of [A-Za-z0-9_-]" >&2; exit 2; }
    install -d -m 750 "$DIR"
    tmp="$(mktemp "$DIR/.twitch.env.XXXXXX")"
    printf 'TWITCH_STREAM_KEY=%s\n' "$key" > "$tmp"
    chown root:hwlive "$tmp"; chmod 640 "$tmp"
    mv -f "$tmp" "$ENV"
    # a running stream keeps the old key until restarted; say so rather than restart it behind the operator's back
    json_status ;;
  clear-key)
    systemctl stop hwlive-stream || true
    rm -f "$ENV"
    json_status ;;
  *)
    echo "refused: hwlive-ctl takes status|start|stop|set-key|clear-key" >&2; exit 64 ;;
esac
