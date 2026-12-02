#!/bin/sh
# Remux one closed FLV to MP4, then remove that FLV.
# nginx-rtmp passes the closed file, its directory, and its basename.
set -eu

rec=${1:-}
dir=${2:-}
base=${3:-}
mp4="${dir}/${base}.mp4"

refuse() {
    echo "recordings: refuse to remove path outside /var/rec/stream-N" >&2
    exit 1
}

# The * in a case pattern matches slashes, so reject ".." and an extra
# directory separately. Only a regular file directly in stream-1..9 qualifies.
case "$rec" in
    *..*) refuse ;;
    /var/rec/stream-[1-9]/*/*) refuse ;;
    /var/rec/stream-[1-9]/*.flv) ;;
    *) refuse ;;
esac
case "$mp4" in
    *..*) refuse ;;
    /var/rec/stream-[1-9]/*/*) refuse ;;
    /var/rec/stream-[1-9]/*.mp4) ;;
    *) refuse ;;
esac

[ -f "$rec" ] && [ ! -L "$rec" ] || refuse
if [ -e "$mp4" ] && { [ -L "$mp4" ] || [ ! -f "$mp4" ]; }; then
    refuse
fi

ffmpeg -y -i "$rec" -c copy "$mp4"

if [ -f "$mp4" ] && [ ! -L "$mp4" ] && [ -f "$rec" ] && [ ! -L "$rec" ]; then
    rm -f -- "$rec"
else
    exit 1
fi
