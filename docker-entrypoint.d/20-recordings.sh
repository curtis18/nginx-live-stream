#!/bin/sh
set -eu

fail() {
    echo "recordings: $1" >&2
    exit 1
}

slot="${RECORD_SLOT:-}"
case "$slot" in
    stream-[1-9]) ;;
    *) fail "RECORD_SLOT must be stream-1 through stream-9" ;;
esac

enabled="${RECORD_ENABLED:-1}"
case "$enabled" in
    1|true|TRUE|yes|YES|on|ON) enabled=1 ;;
    0|false|FALSE|no|NO|off|OFF) enabled=0 ;;
    *) fail "RECORD_ENABLED must be 0 or 1" ;;
esac

max_size="${RECORD_MAX_SIZE:-2048m}"
case "$max_size" in
    ""|*[!0-9kKmMgG]*) fail "RECORD_MAX_SIZE must look like 2048m" ;;
esac
case "$max_size" in
    [0-9]*) ;;
    *) fail "RECORD_MAX_SIZE must look like 2048m" ;;
esac

interval="${RECORD_INTERVAL:-1h}"
case "$interval" in
    ""|*[!0-9smhdw]*) fail "RECORD_INTERVAL must look like 1h" ;;
esac
case "$interval" in
    [0-9]*) ;;
    *) fail "RECORD_INTERVAL must look like 1h" ;;
esac

mkdir -p "/var/rec/${slot}" /tmp/live /var/log/nginx-live
chown nginx:nginx /var/rec "/var/rec/${slot}" /tmp/live
chmod 750 /var/rec "/var/rec/${slot}" /tmp/live

# The log directory is a host bind mount. Leave the host owner in place and give
# the nginx group write access, so the user running haproxy/render.sh can still
# prune surplus stream directories. nginx (uid 101) is in that group.
chgrp nginx /var/log/nginx-live
chmod 0775 /var/log/nginx-live

# Create the log files before nginx opens them so they stay owned by nginx.
# The log-rotate sidecar runs as the same uid and can then truncate them.
umask 022
for file in rtmp.log publish.log; do
    touch "/var/log/nginx-live/${file}"
    chown nginx:nginx "/var/log/nginx-live/${file}"
    chmod 0644 "/var/log/nginx-live/${file}"
done

tmp=$(mktemp /etc/nginx/record.conf.XXXXXX)
trap 'rm -f "$tmp"' EXIT
if [ "$enabled" = "1" ]; then
    {
        printf 'record_path /var/rec/%s;\n' "$slot"
        printf 'record_unique on;\n'
        printf 'record_interval %s;\n' "$interval"
        printf 'record_max_size %s;\n' "$max_size"
        printf 'record all;\n'
        printf '%s\n' 'exec_record_done /usr/local/bin/remux-recording.sh $path $dirname $basename;'
    } > "$tmp"
else
    printf 'record off;\n' > "$tmp"
fi
mv "$tmp" /etc/nginx/record.conf
trap - EXIT

if [ "$enabled" = "1" ]; then
    echo "recordings: writing to /var/rec/${slot} (max ${max_size}, interval ${interval})"
else
    echo "recordings: disabled by RECORD_ENABLED=0"
fi
