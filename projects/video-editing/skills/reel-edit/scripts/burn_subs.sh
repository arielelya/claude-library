#!/bin/bash
# Draw the subtitle frames and lay them over the video in one encode.
# usage: burn_subs.sh <video> <subs_dir from build_subs.py> <out.mp4>
# Uses the Heebo font in ~/.cache/fonts/heebo and handles HDR (iPhone HLG) and SDR footage.
set -euo pipefail
VIDEO="$1"; SUBS="$2"; OUT="$3"
HERE="$(cd "$(dirname "$0")" && pwd)"
FONT="$HOME/.cache/fonts/heebo/Heebo-wght.ttf"
[ -f "$FONT" ] || { echo "Heebo missing: download it from Google Fonts into $FONT"; exit 1; }

TRC=$(ffprobe -v error -select_streams v:0 -show_entries stream=color_transfer -of csv=p=0 "$VIDEO")
MODE=sdr; [ "$TRC" = "arib-std-b67" ] && MODE=hdr
# subtitle frames are drawn at 1080x1920; scale them to the video (e.g. 4K straight from the iPhone)
VW=$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of csv=p=0 "$VIDEO")
VH=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$VIDEO")

BIN="$SUBS/render_subs"
[ -x "$BIN" ] || swiftc -O "$HERE/render_subs.swift" -o "$BIN"
rm -rf "$SUBS/frames"; mkdir -p "$SUBS/frames"
"$BIN" "$FONT" "$SUBS/states.json" "$SUBS/frames" "$MODE"

if [ "$MODE" = hdr ]; then
  SUB="format=rgba,scale=out_color_matrix=bt2020:out_range=tv,format=yuva420p10le"
  ENC=(-c:v hevc_videotoolbox -profile:v main10 -pix_fmt p010le -b:v 45M -tag:v hvc1
       -color_primaries bt2020 -color_trc arib-std-b67 -colorspace bt2020nc -color_range tv)
  OV="overlay=format=yuv420p10:eof_action=pass"
else
  SUB="format=rgba"
  ENC=(-c:v hevc_videotoolbox -pix_fmt yuv420p -b:v 30M -tag:v hvc1)
  OV="overlay=eof_action=pass"
fi
ffmpeg -hide_banner -loglevel error -n -i "$VIDEO" -f concat -safe 0 -i "$SUBS/concat.txt" \
  -filter_complex "[1:v]fps=60,scale=${VW}:${VH}:flags=lanczos,${SUB}[s];[0:v][s]${OV}[v]" -map "[v]" -map 0:a "${ENC[@]}" \
  -c:a copy -movflags +faststart "$OUT"
echo "subtitled ($MODE) -> $OUT"
