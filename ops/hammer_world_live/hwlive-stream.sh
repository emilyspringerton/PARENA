#!/usr/bin/env bash
# Hammer World Live, step 2 (stream): capture the virtual display and push it to Twitch.
#   720p, 24 fps, a keyframe every 48 frames (2 s), libx264 veryfast CBR, AAC stereo: the game's own audio, recorded from hwlive-audio's
#   null sink (Chrome plays into it); silence if that sound server is not there. Step 5 mixes MIXFORGE into the same sink.
# FFmpeg is both encoder and transport for now; step 7 swaps the RTMP push for PARENA's sender and keeps FFmpeg as the encoder.
#
# env:  TWITCH_STREAM_KEY   required (from /etc/hwlive/twitch.env, root:hwlive 0640; never printed: ffmpeg's messages are masked)
#       TWITCH_INGEST       default rtmp://live.twitch.tv/app
#       HWLIVE_OUT          overrides the whole destination (a test: HWLIVE_OUT=/tmp/t.flv, or "-" with HWLIVE_FMT=null)
#       HWLIVE_FMT          output muxer, default flv
#       HWLIVE_AUDIO        "game" (default: the hwlive sink's monitor when the sound server answers) or "silent"
set -euo pipefail
INGEST="${TWITCH_INGEST:-rtmp://live.twitch.tv/app}"
if [ -z "${HWLIVE_OUT:-}" ]; then
  : "${TWITCH_STREAM_KEY:?no stream key: put TWITCH_STREAM_KEY=... in /etc/hwlive/twitch.env}"
  OUT="$INGEST/$TWITCH_STREAM_KEY"
else
  OUT="$HWLIVE_OUT"
fi
KEY="${TWITCH_STREAM_KEY:-}"

# the game's audio when hwlive-audio is up; otherwise the old silent track, so a missing sound server never stops the stream
AUDIO_IN=(-f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100)
if [ "${HWLIVE_AUDIO:-game}" != silent ] && [ -S "${PULSE_SERVER#unix:}" ]; then
  AUDIO_IN=(-thread_queue_size 1024 -f pulse -sample_rate 44100 -channels 2 -i hwlive.monitor)
else
  echo "hwlive-stream: no game audio (HWLIVE_AUDIO=${HWLIVE_AUDIO:-game}, socket ${PULSE_SERVER:-unset}); streaming silence" >&2
fi

mask() { if [ -n "$KEY" ]; then sed -u "s|$KEY|<stream key>|g"; else cat; fi; }

ffmpeg -hide_banner -nostdin -loglevel "${HWLIVE_LOGLEVEL:-warning}" -stats_period 30 \
  -thread_queue_size 64 -f x11grab -framerate 24 -video_size 1280x720 -draw_mouse 0 -i :99 \
  "${AUDIO_IN[@]}" \
  -map 0:v -map 1:a \
  -c:v libx264 -preset veryfast -profile:v main -pix_fmt yuv420p -r 24 \
  -g 48 -keyint_min 48 -sc_threshold 0 \
  -b:v 2500k -maxrate 2500k -bufsize 5000k -x264-params nal-hrd=cbr \
  -af aresample=async=1000 -c:a aac -b:a 128k -ar 44100 \
  -f "${HWLIVE_FMT:-flv}" "$OUT" 2>&1 | mask
