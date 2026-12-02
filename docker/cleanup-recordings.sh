#!/bin/sh
set -eu

hours="${RECORD_RETENTION_HOURS:-2}"
case "$hours" in
    ''|*[!0-9]*) echo "recordings-cleanup: RECORD_RETENTION_HOURS must be a number" >&2; exit 1 ;;
esac
[ "$hours" -ge 1 ] || { echo "recordings-cleanup: RECORD_RETENTION_HOURS must be at least 1" >&2; exit 1; }

# find has no hour unit. RECORD_RETENTION_HOURS=2 deletes files older than 120 minutes.
minutes=$((hours * 60))

while true; do
    # A finished hour has both files. Remove the FLV once its MP4 exists.
    # The hour still being written has no MP4, so it stays.
    find /var/rec -type f -name '*.flv' -exec sh -c '
        for flv do
            case "$flv" in
                *..*) continue ;;
                /var/rec/stream-[1-9]/*/*) continue ;;
                /var/rec/stream-[1-9]/*.flv) ;;
                *) continue ;;
            esac
            [ -f "$flv" ] && [ ! -L "$flv" ] || continue
            mp4="${flv%.flv}.mp4"
            case "$mp4" in
                *..*) continue ;;
                /var/rec/stream-[1-9]/*/*) continue ;;
                /var/rec/stream-[1-9]/*.mp4) ;;
                *) continue ;;
            esac
            if [ -f "$mp4" ] && [ ! -L "$mp4" ]; then
                rm -f -- "$flv"
            fi
        done
    ' sh {} + 2>/dev/null || true
    find /var/rec -type f -mmin +"$minutes" -delete 2>/dev/null || true
    sleep 600
done
