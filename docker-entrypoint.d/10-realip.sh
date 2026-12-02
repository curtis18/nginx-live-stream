#!/bin/sh
set -eu

fail() {
    echo "realip: $1" >&2
    exit 1
}

hex_to_ip() {
    # /proc/net/route stores each address as four little-endian hex bytes.
    hex=$1
    [ "${#hex}" -eq 8 ] || return 1
    b1=$(printf '%d' "0x$(printf '%s' "$hex" | cut -c7-8)")
    b2=$(printf '%d' "0x$(printf '%s' "$hex" | cut -c5-6)")
    b3=$(printf '%d' "0x$(printf '%s' "$hex" | cut -c3-4)")
    b4=$(printf '%d' "0x$(printf '%s' "$hex" | cut -c1-2)")
    printf '%s.%s.%s.%s' "$b1" "$b2" "$b3" "$b4"
}

default_gateway() {
    [ -r /proc/net/route ] || return 1
    hex=$(awk '$2 == "00000000" { print $3; exit }' /proc/net/route 2>/dev/null || true)
    [ -n "$hex" ] || return 1
    hex_to_ip "$hex"
}

cidrs="${TRUSTED_PROXY_CIDRS:-auto}"

case "$cidrs" in
    auto|AUTO|"")
        cidrs="127.0.0.1 ::1"
        gw=$(default_gateway || true)
        case "$gw" in
            ""|0.0.0.0) ;;
            *) cidrs="$cidrs $gw" ;;
        esac
        ;;
esac

tmp=$(mktemp /etc/nginx/realip.conf.XXXXXX)
trap 'rm -f "$tmp"' EXIT

count=0
for cidr in $cidrs; do
    case "$cidr" in
        *[!0-9A-Fa-f:./]*) fail "invalid address or CIDR: $cidr" ;;
    esac
    printf 'set_real_ip_from %s;\n' "$cidr" >> "$tmp"
    count=$((count + 1))
done
[ "$count" -gt 0 ] || fail "TRUSTED_PROXY_CIDRS has no addresses"

printf 'real_ip_header X-Forwarded-For;\n' >> "$tmp"
printf 'real_ip_recursive on;\n' >> "$tmp"

mv "$tmp" /etc/nginx/realip.conf
trap - EXIT

echo "realip: trusting X-Forwarded-For from: ${cidrs}"
