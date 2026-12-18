ARG ALPINE_IMAGE=alpine:3.24.4@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf
ARG NGINX_IMAGE=nginx:1.30.9-alpine3.24@sha256:f4d899d80aace5e118306956588eb256be0a1bcac97058d98e4788cd1c9082d5
ARG NGINX_VERSION=1.30.9
ARG NGINX_RTMP_MODULE_VERSION=1.2.2

FROM ${ALPINE_IMAGE} AS builder

ARG NGINX_VERSION
ARG NGINX_RTMP_MODULE_VERSION

RUN apk add --no-cache \
        ca-certificates \
        gcc \
        libc-dev \
        make \
        openssl-dev \
        pcre2-dev \
        zlib-dev \
        wget \
        tar

RUN wget -q "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" -O /tmp/nginx.tar.gz \
    && echo "ac9d2bdee6da1f98e12eedf25775048dab2ca2253a4979f54f0402eaaf414039  /tmp/nginx.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/nginx.tar.gz -C /tmp

RUN wget -q "https://github.com/arut/nginx-rtmp-module/archive/refs/tags/v${NGINX_RTMP_MODULE_VERSION}.tar.gz" -O /tmp/rtmp.tar.gz \
    && echo "07f19b7bffec5e357bb8820c63e5281debd45f5a2e6d46b1636d9202c3e09d78  /tmp/rtmp.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/rtmp.tar.gz -C /tmp \
    && mv /tmp/nginx-rtmp-module-* /tmp/nginx-rtmp-module

RUN cd "/tmp/nginx-${NGINX_VERSION}" \
    && ./configure \
        --with-compat \
        --add-dynamic-module=../nginx-rtmp-module \
    && make -j2 modules

FROM ${NGINX_IMAGE}

ARG NGINX_VERSION

COPY --from=builder "/tmp/nginx-${NGINX_VERSION}/objs/ngx_rtmp_module.so" /etc/nginx/modules/
COPY --from=builder /tmp/nginx-rtmp-module/stat.xsl /etc/nginx/stat.xsl

RUN apk add --no-cache \
        ffmpeg \
        libxslt \
        openssl \
        wget \
    && mkdir -p /www /var/rec /tmp/live /var/log/nginx-live \
    && chown nginx:nginx /var/rec /tmp/live /var/log/nginx-live \
    && printf '%s\n' \
        'location ^~ /control/ {' \
        '    return 404;' \
        '}' \
        '' \
        'location = /stat {' \
        '    if ($host != "127.0.0.1") {' \
        '        return 404;' \
        '    }' \
        '    allow 127.0.0.1;' \
        '    allow ::1;' \
        '    deny all;' \
        '    expires -1;' \
        '    default_type text/xml;' \
        '    js_header_filter stat.fix_type;' \
        '    rtmp_stat all;' \
        '    xslt_stylesheet /etc/nginx/stat.xsl;' \
        '}' > /etc/nginx/control.conf \
    && : > /etc/nginx/player-auth.conf \
    && : > /etc/nginx/hls-auth.conf \
    && printf '%s\n' \
        'set_real_ip_from 127.0.0.1;' \
        'set_real_ip_from ::1;' \
        'real_ip_header X-Forwarded-For;' \
        'real_ip_recursive on;' > /etc/nginx/realip.conf \
    && printf '%s\n' 'allow publish all;' > /etc/nginx/rtmp-publish-allow.conf \
    && printf '%s\n' 'record off;' > /etc/nginx/record.conf \
    && printf '%s\n' \
        'location = /internal/publish-check {' \
        '    default_type text/plain;' \
        '    access_log /var/log/nginx-live/publish.log publish_safe;' \
        '    if ($host != "127.0.0.1") {' \
        '        return 404;' \
        '    }' \
        '    if ($arg_name != "0") {' \
        '        return 403;' \
        '    }' \
        '    return 200 "ok\n";' \
        '}' > /etc/nginx/publish-check.conf

COPY nginx.conf /etc/nginx/nginx.conf
COPY docker/stat-content-type.js /etc/nginx/stat.js
COPY www/ /www/
COPY docker-entrypoint.d/ /docker-entrypoint.d/
COPY docker/remux-recording.sh /usr/local/bin/remux-recording.sh
RUN chmod +x /docker-entrypoint.d/*.sh /usr/local/bin/remux-recording.sh \
    && nginx -t

VOLUME /var/rec

EXPOSE 80 1935

STOPSIGNAL SIGQUIT

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -qO- http://127.0.0.1/healthz || exit 1

CMD ["nginx", "-g", "daemon off;"]
