#!/bin/sh
set -eu

root="${LOG_ROOT:-/logs}"
keep="${LOG_RETENTION_DAYS:-30}"

case "$keep" in
    ''|*[!0-9]*) keep=30 ;;
esac
[ "$keep" -ge 1 ] || keep=30

while true; do
    today=$(date +%Y%m%d)
    for file in "$root"/*/*.log; do
        [ -f "$file" ] || continue
        [ -s "$file" ] || continue

        dir=${file%/*}
        marker="$dir/.last-rotate-${file##*/}"
        last=""
        [ -f "$marker" ] && last=$(cat "$marker" 2>/dev/null || true)
        [ "$last" = "$today" ] && continue

        archive="$file-$today"
        suffix=1
        while [ -e "$archive" ] || [ -e "$archive.gz" ]; do
            archive="$file-$today-$suffix"
            suffix=$((suffix + 1))
        done

        if ! cp "$file" "$archive" 2>/dev/null; then
            echo "log-rotate: cannot copy $file" >&2
            continue
        fi
        if ! : > "$file" 2>/dev/null; then
            rm -f "$archive"
            echo "log-rotate: cannot truncate $file" >&2
            continue
        fi
        if ! gzip -f "$archive" 2>/dev/null; then
            echo "log-rotate: cannot compress $archive" >&2
            continue
        fi
        printf '%s\n' "$today" > "$marker" 2>/dev/null || true
    done

    find "$root" -type f -name '*.log-*.gz' -mtime +"$keep" -delete 2>/dev/null || true
    sleep 3600
done
