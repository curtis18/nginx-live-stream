#!/bin/sh
set -eu

fail() {
    echo "control-auth: $1" >&2
    exit 1
}

check_user() {
    case "$1" in
        *:*|*'
'*) fail "$2 must not contain ':' or a newline" ;;
    esac
}

check_pass() {
    case "$1" in
        *'
'*) fail "$2 must not contain a newline" ;;
    esac
}

write_htpasswd() {
    user=$1
    pass=$2
    dest=$3
    hash=$(printf '%s' "$pass" | openssl passwd -6 -stdin)
    printf '%s:%s\n' "$user" "$hash" > "$dest"
    chown root:nginx "$dest"
    chmod 0640 "$dest"
}

auth_user="${AUTH_USER:-admin}"
auth_pass="${AUTH_PASSWORD:-}"
auth_pass_file="${AUTH_PASSWORD_FILE:-}"
if [ -n "$auth_pass_file" ]; then
    [ -r "$auth_pass_file" ] || fail "AUTH_PASSWORD_FILE is not readable: $auth_pass_file"
    auth_pass=$(cat "$auth_pass_file")
fi

if [ -z "$auth_user" ] || [ -z "$auth_pass" ]; then
    fail "AUTH_USER and AUTH_PASSWORD or AUTH_PASSWORD_FILE are required"
fi

check_user "$auth_user" AUTH_USER
check_pass "$auth_pass" AUTH_PASSWORD
write_htpasswd "$auth_user" "$auth_pass" /etc/nginx/auth.htpasswd

cat > /etc/nginx/player-auth.conf <<'EOF'
auth_basic "Stream";
auth_basic_user_file /etc/nginx/auth.htpasswd;
EOF

hls_mode="${HLS_AUTH:-on}"
case "$hls_mode" in
    on|ON|1) hls_mode=on ;;
    off|OFF|0) hls_mode=off ;;
    *) fail "HLS_AUTH must be on or off" ;;
esac

if [ "$hls_mode" = "on" ]; then
    cat > /etc/nginx/hls-auth.conf <<'EOF'
auth_basic "Stream";
auth_basic_user_file /etc/nginx/auth.htpasswd;
EOF
    hls_state="on"
else
    : > /etc/nginx/hls-auth.conf
    hls_state="off"
fi

cat > /etc/nginx/control.conf <<'EOF'
location ^~ /control/ {
    auth_basic "Stream";
    auth_basic_user_file /etc/nginx/auth.htpasswd;
    limit_except GET { deny all; }
    if ($http_x_stream_control != "1") { return 403; }
    limit_req zone=admin burst=5 nodelay;
    expires -1;
    rtmp_control all;
}

location = /stat {
    auth_basic "Stream";
    auth_basic_user_file /etc/nginx/auth.htpasswd;
    limit_req zone=admin burst=5 nodelay;
    expires -1;
    default_type text/xml;
    js_header_filter stat.fix_type;
    rtmp_stat all;
    xslt_stylesheet /etc/nginx/stat.xsl;
}
EOF

echo "control-auth: player authentication is required for user '${auth_user}'; HLS authentication is ${hls_state}"
