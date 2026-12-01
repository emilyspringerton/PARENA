#!/usr/bin/env bash
# Hammer World Live, steps 1-2: install the virtual display, Chrome and the GUI's files on the cloud box and start them (render),
# and install the stream service (not started: going live needs the stream key in /etc/hwlive/twitch.env and a decision).
# Run as root on the box, from a copy of this directory:   bash install.sh
# Idempotent: re-running updates the GUI's files (git pull) and restarts the two services.
#
#   hwlive user        runs Xvfb and Chrome (never root)
#   /srv/hwlive/shankpit   a sparse clone of SHANKPIT with only apps/netkit (the SHANKPHONE page: survival.wasm + nk-host.js)
#   nginx 127.0.0.1:8095   serves it to the box's own Chrome; loopback only
#   hwlive-display     Xvfb :99, 1280x720x24
#   hwlive-gui         Chrome kiosk on :99 at index.html#live, software compositing (no GPU)
#   hwlive-shot        one PNG of the display (step 1's "done" check)
#   hwlive-stream      the display -> Twitch (720p24, keyframe every 48); started only by hand or by Iduna (step 3)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
need=()
command -v Xvfb >/dev/null || need+=(xvfb)
command -v ffmpeg >/dev/null || need+=(ffmpeg)
dpkg -s fonts-dejavu-core >/dev/null 2>&1 || need+=(fonts-dejavu-core)
if [ ${#need[@]} -gt 0 ]; then apt-get update -qq; apt-get install -y -qq --no-install-recommends "${need[@]}"; fi
if ! command -v google-chrome-stable >/dev/null; then
  d="$(mktemp -d)"
  curl -fsSL -o "$d/chrome.deb" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
  apt-get install -y -qq "$d/chrome.deb"
  rm -rf "$d"
fi

id hwlive >/dev/null 2>&1 || useradd --system --home-dir /var/lib/hwlive --create-home --shell /usr/sbin/nologin hwlive

mkdir -p /srv/hwlive
if [ ! -d /srv/hwlive/shankpit/.git ]; then
  git clone -q --depth 1 --filter=blob:none --sparse https://github.com/emilyspringerton/SHANKPIT /srv/hwlive/shankpit
  git -C /srv/hwlive/shankpit sparse-checkout set apps/netkit
else
  git -C /srv/hwlive/shankpit pull -q --ff-only
fi
chmod -R a+rX /srv/hwlive

install -m 644 "$HERE/nginx-hwlive.conf" /etc/nginx/sites-enabled/hwlive.conf
nginx -t -q && systemctl reload nginx

install -m 644 "$HERE/hwlive-display.service" "$HERE/hwlive-gui.service" "$HERE/hwlive-stream.service" /etc/systemd/system/
install -m 755 "$HERE/hwlive-shot.sh" /usr/local/bin/hwlive-shot
install -m 755 "$HERE/hwlive-stream.sh" /usr/local/bin/hwlive-stream
install -d -m 750 -o root -g hwlive /etc/hwlive   # twitch.env goes here: TWITCH_STREAM_KEY=..., root:hwlive 0640
systemctl daemon-reload
systemctl enable -q hwlive-display hwlive-gui
systemctl restart hwlive-display
sleep 1
systemctl restart hwlive-gui

echo "hwlive: GUI from SHANKPIT $(git -C /srv/hwlive/shankpit rev-parse --short HEAD); give it ~10 s, then: hwlive-shot /tmp/hwlive.png"
