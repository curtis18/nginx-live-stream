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

control_user="${CONTROL_USER:-}"
control_pass="${CONTROL_PASSWORD:-}"
control_pass_file="${CONTROL_PASSWORD_FILE:-}"
if [ -n "$control_pass_file" ]; then
    [ -r "$control_pass_file" ] || fail "CONTROL_PASSWORD_FILE is not readable: $control_pass_file"
    control_pass=$(cat "$control_pass_file")
fi

viewer_user="${VIEWER_USER:-}"
viewer_pass="${VIEWER_PASSWORD:-}"
viewer_pass_file="${VIEWER_PASSWORD_FILE:-}"
if [ -n "$viewer_pass_file" ]; then
    [ -r "$viewer_pass_file" ] || fail "VIEWER_PASSWORD_FILE is not readable: $viewer_pass_file"
    viewer_pass=$(cat "$viewer_pass_file")
fi

viewer_mode="${VIEWER_AUTH:-auto}"
case "$viewer_mode" in
    auto|AUTO|"") viewer_mode=auto ;;
    on|ON|true|TRUE|1) viewer_mode=on ;;
    off|OFF|false|FALSE|0) viewer_mode=off ;;
    *) fail "VIEWER_AUTH must be auto, on, or off" ;;
esac

reuses_admin=0
if [ "$viewer_mode" = "on" ] && [ -z "$viewer_pass" ]; then
    fail "VIEWER_AUTH=on requires VIEWER_PASSWORD or VIEWER_PASSWORD_FILE"
fi

# auto keeps the player page protected when only the admin account exists,
# which matches earlier releases. A separate viewer password never reuses it.
if [ "$viewer_mode" = "auto" ] && [ -z "$viewer_pass" ] &&
   [ -n "$control_user" ] && [ -n "$control_pass" ]; then
    viewer_user="$control_user"
    viewer_pass="$control_pass"
    reuses_admin=1
fi

if [ "$viewer_mode" != "off" ] && [ -n "$viewer_pass" ]; then
    [ -n "$viewer_user" ] || viewer_user="viewer"
    check_user "$viewer_user" VIEWER_USER
    check_pass "$viewer_pass" VIEWER_PASSWORD
    write_htpasswd "$viewer_user" "$viewer_pass" /etc/nginx/viewer.htpasswd
    cat > /etc/nginx/viewer-auth.conf <<'EOF'
auth_basic "Stream viewer";
auth_basic_user_file /etc/nginx/viewer.htpasswd;
EOF
    if [ "$reuses_admin" = "1" ]; then
        viewer_state="enabled with the admin account (set VIEWER_PASSWORD for a separate viewer login)"
    else
        viewer_state="enabled for user '${viewer_user}'"
    fi
else
    : > /etc/nginx/viewer-auth.conf
    viewer_state="public (VIEWER_AUTH=${viewer_mode})"
fi

if [ -z "$control_user" ] || [ -z "$control_pass" ]; then
    cat > /etc/nginx/control.conf <<'EOF'
location ^~ /control/ {
    return 404;
}

location = /stat {
    if ($host != "127.0.0.1") {
        return 404;
    }
    allow 127.0.0.1;
    allow ::1;
    deny all;
    expires -1;
    default_type text/xml;
    js_header_filter stat.fix_type;
    rtmp_stat all;
    xslt_stylesheet /etc/nginx/stat.xsl;
}
EOF
    echo "control-auth: viewer authentication is ${viewer_state}; admin credentials are not set, so /control is disabled and /stat is container-local only"
    exit 0
fi

check_user "$control_user" CONTROL_USER
check_pass "$control_pass" CONTROL_PASSWORD
write_htpasswd "$control_user" "$control_pass" /etc/nginx/control.htpasswd

cat > /etc/nginx/control.conf <<'EOF'
location ^~ /control/ {
    auth_basic "Stream admin";
    auth_basic_user_file /etc/nginx/control.htpasswd;
    limit_except GET { deny all; }
    if ($http_x_stream_control != "1") { return 403; }
    limit_req zone=admin burst=5 nodelay;
    expires -1;
    rtmp_control all;
}

location = /stat {
    auth_basic "Stream admin";
    auth_basic_user_file /etc/nginx/control.htpasswd;
    limit_req zone=admin burst=5 nodelay;
    expires -1;
    default_type text/xml;
    js_header_filter stat.fix_type;
    rtmp_stat all;
    xslt_stylesheet /etc/nginx/stat.xsl;
}
EOF

echo "control-auth: viewer authentication is ${viewer_state}; admin authentication is enabled for user '${control_user}'"
