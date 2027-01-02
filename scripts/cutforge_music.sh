#!/usr/bin/env bash
# The songs behind CUTFORGE's Music button: COZYTOWN's soundtrack, rendered from its scores (stdlib/shankpit/cozy_music.prn, played by SHANKPIT's
# packages/audio/cozy_music.c) and packed as MP3, which Windows reads by itself. No recording is kept in git.
#   scripts/cutforge_music.sh <SHANKPIT checkout> <out-dir>        needs gcc, make, ffmpeg
set -euo pipefail
S="$(cd "${1:?usage: cutforge_music.sh <SHANKPIT checkout> <out-dir>}" && pwd)"; mkdir -p "${2:?usage: cutforge_music.sh <SHANKPIT checkout> <out-dir>}"; O="$(cd "$2" && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
make -s -C "$S" cozy-album OUT="$W" >/dev/null
n=0
for f in "$W"/CozyTown*.wav; do
  b="$(basename "$f" .wav)"; n=$((n+1)); t="${b#CozyTown ? - }"
  ffmpeg -nostdin -v error -y -i "$f" -c:a libmp3lame -q:a 3 -id3v2_version 3 -metadata title="$t" -metadata album="CozyTown" -metadata artist="EINHORN_INDUSTRIAL" -metadata track="$n/7" "$O/$b.mp3"
done
[ "$n" = 7 ] || { echo "$n songs, wanted 7" >&2; exit 1; }
du -sh "$O" | cut -f1
