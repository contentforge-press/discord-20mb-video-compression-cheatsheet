#!/usr/bin/env bash
# Turn "this clip must be 19MB" into the two-pass ffmpeg command that hits it.
# Usage: ./ffmpeg-for-size.sh input.mp4 19 [--run]
set -euo pipefail

IN="${1:?usage: ffmpeg-for-size.sh input.mp4 19 [--run]}"
TARGET_MB="${2:?target size in MB, e.g. 19}"
RUN="${3:-}"
AUDIO_KBPS="${AUDIO_KBPS:-96}"

command -v ffprobe >/dev/null || { echo "ffprobe not found (install ffmpeg)" >&2; exit 1; }

DUR=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$IN")
TOTAL_KBPS=$(awk -v mb="$TARGET_MB" -v d="$DUR" 'BEGIN{printf "%.0f", mb*8*1000/d}')
VIDEO_KBPS=$(awk -v t="$TOTAL_KBPS" -v a="$AUDIO_KBPS" 'BEGIN{printf "%.0f", (t-a)*0.98}')
MAXRATE=$(awk -v v="$VIDEO_KBPS" 'BEGIN{printf "%.0f", v*1.2}')
BUFSIZE=$(awk -v v="$VIDEO_KBPS" 'BEGIN{printf "%.0f", v*2}')
OUT="${IN%.*}-${TARGET_MB}mb.mp4"

cat <<EOF
input        $IN
duration     ${DUR}s
target       ${TARGET_MB} MB (decimal)
total        ${TOTAL_KBPS} kbps
video        ${VIDEO_KBPS} kbps  (audio ${AUDIO_KBPS} kbps, ~2% container overhead)

# 1st pass
ffmpeg -y -i "$IN" -c:v libx264 -b:v ${VIDEO_KBPS}k -maxrate ${MAXRATE}k -bufsize ${BUFSIZE}k \\
       -pix_fmt yuv420p -pass 1 -passlogfile /tmp/ffpass -an -f mp4 /dev/null

# 2nd pass
ffmpeg -i "$IN" -c:v libx264 -b:v ${VIDEO_KBPS}k -maxrate ${MAXRATE}k -bufsize ${BUFSIZE}k \\
       -pix_fmt yuv420p -pass 2 -passlogfile /tmp/ffpass \\
       -c:a aac -b:a ${AUDIO_KBPS}k -movflags +faststart "$OUT"

wc -c "$OUT"   # must be under 20,000,000 bytes for Discord free
EOF

if [ "$RUN" = "--run" ]; then
  echo "→ encoding $OUT"
  ffmpeg -y -loglevel error -i "$IN" -c:v libx264 -b:v "${VIDEO_KBPS}k" -maxrate "${MAXRATE}k" \
         -bufsize "${BUFSIZE}k" -pix_fmt yuv420p -pass 1 -passlogfile /tmp/ffpass -an -f mp4 /dev/null
  ffmpeg -loglevel error -i "$IN" -c:v libx264 -b:v "${VIDEO_KBPS}k" -maxrate "${MAXRATE}k" \
         -bufsize "${BUFSIZE}k" -pix_fmt yuv420p -pass 2 -passlogfile /tmp/ffpass \
         -c:a aac -b:a "${AUDIO_KBPS}k" -movflags +faststart "$OUT"
  wc -c "$OUT"
fi
