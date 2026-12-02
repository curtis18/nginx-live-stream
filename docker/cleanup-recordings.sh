#!/bin/sh
set -eu

days="${RECORD_RETENTION_DAYS:-14}"
case "$days" in
    ''|*[!0-9]*) echo "recordings-cleanup: RECORD_RETENTION_DAYS must be a number" >&2; exit 1 ;;
esac
[ "$days" -ge 1 ] || { echo "recordings-cleanup: RECORD_RETENTION_DAYS must be at least 1" >&2; exit 1; }

while true; do
    find /var/rec -type f -mtime +"$days" -delete 2>/dev/null || true
    sleep 3600
done
