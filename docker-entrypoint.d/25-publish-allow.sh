#!/bin/sh
set -eu

fail() {
    echo "publish-allow: $1" >&2
    exit 1
}

rules="${RTMP_PUBLISH_ALLOW:-all}"

tmp=$(mktemp /etc/nginx/rtmp-publish-allow.conf.XXXXXX)
trap 'rm -f "$tmp"' EXIT

case "$rules" in
    ""|all|ALL|"*")
        printf '%s\n' 'allow publish all;' > "$tmp"
        ;;
    *)
        count=0
        for rule in $(printf '%s' "$rules" | tr ',' ' '); do
            case "$rule" in
                *[!0-9A-Fa-f:./]*) fail "invalid address or CIDR: $rule" ;;
            esac
            printf 'allow publish %s;\n' "$rule" >> "$tmp"
            count=$((count + 1))
        done
        [ "$count" -gt 0 ] || fail "RTMP_PUBLISH_ALLOW has no addresses"
        printf '%s\n' 'deny publish all;' >> "$tmp"
        ;;
esac

mv "$tmp" /etc/nginx/rtmp-publish-allow.conf
trap - EXIT

case "$rules" in
    ""|all|ALL|"*")
        echo "publish-allow: no IP allowlist; all publish addresses are allowed"
        ;;
    *)
        echo "publish-allow: allowing ${count} publish address rule(s)"
        ;;
esac
