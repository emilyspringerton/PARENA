#!/usr/bin/env bash
# One PNG of Hammer World Live's virtual display (:99), as the stream would see it.   hwlive-shot [out.png]
set -euo pipefail
out="${1:-/tmp/hwlive.png}"
ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -video_size 1280x720 -i :99 -frames:v 1 "$out"
echo "$out"
