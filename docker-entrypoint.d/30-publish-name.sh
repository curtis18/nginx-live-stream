#!/bin/sh
set -eu

fail() {
    echo "publish-name: $1" >&2
    exit 1
}

if [ ! -f /www/stream.json ]; then
    fail "/www/stream.json is missing"
fi

name=$(tr -d '\n' < /www/stream.json | sed -n 's/.*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')

case "$name" in
    ""|*[!A-Za-z0-9._-]*)
        fail "stream.json name must contain only letters, digits, '.', '_' or '-'"
        ;;
esac

token="${PUBLISH_TOKEN:-}"
token_file="${PUBLISH_TOKEN_FILE:-}"
if [ -n "$token_file" ]; then
    [ -r "$token_file" ] || fail "PUBLISH_TOKEN_FILE is not readable: $token_file"
    token=$(cat "$token_file")
fi

enabled="${PUBLISH_TOKEN_ENABLED:-1}"
case "$enabled" in
    1|true|TRUE|yes|YES|on|ON) enabled=1 ;;
    0|false|FALSE|no|NO|off|OFF) enabled=0 ;;
    *) fail "PUBLISH_TOKEN_ENABLED must be on or off" ;;
esac

if [ -n "$token" ]; then
    case "$token" in
        *[!A-Za-z0-9._~-]*) fail "PUBLISH_TOKEN may contain only letters, digits, '.', '_', '~' or '-'" ;;
    esac
    [ "${#token}" -ge 16 ] || fail "PUBLISH_TOKEN must be at least 16 characters"
fi

if [ "$enabled" = "0" ]; then
    token=""
fi

tmp=$(mktemp /etc/nginx/publish-check.conf.XXXXXX)
trap 'rm -f "$tmp"' EXIT
{
    printf '%s\n' 'location = /internal/publish-check {'
    printf '%s\n' '    default_type text/plain;'
    printf '%s\n' '    access_log /var/log/nginx-live/publish.log publish_safe;'
    printf '%s\n' '    if ($host != "127.0.0.1") {'
    printf '%s\n' '        return 404;'
    printf '%s\n' '    }'
    printf '    if ($arg_name != "%s") {\n' "$name"
    printf '%s\n' '        return 403;'
    printf '%s\n' '    }'
    if [ -n "$token" ]; then
        printf '    if ($arg_token != "%s") {\n' "$token"
        printf '%s\n' '        return 403;'
        printf '%s\n' '    }'
    fi
    printf '%s\n' '    return 200 "ok\n";'
    printf '%s\n' '}'
} > "$tmp"
mv "$tmp" /etc/nginx/publish-check.conf
trap - EXIT

if [ -n "$token" ]; then
    echo "publish-name: accepting RTMP stream key '${name}' with PUBLISH_TOKEN"
elif [ "$enabled" = "0" ]; then
    echo "publish-name: accepting RTMP stream key '${name}' without a token (PUBLISH_TOKEN_ENABLED=0 for this stream)"
else
    echo "publish-name: accepting RTMP stream key '${name}' without a token (PUBLISH_TOKEN is empty)" >&2
fi
