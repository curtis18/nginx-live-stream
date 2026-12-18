# nginx-live-stream

Nine isolated nginx RTMP/HLS stream containers.

- RTMP ingest is direct on the host ports in `.env` (default **1935–1943**).
- Each container serves its own HTML5 player and HLS playlist over HTTP.
- HAProxy terminates TLS on **HTTPS_PORT** (default **443**) and forwards each public hostname to one container.
- The container HTTP ports in `.env` (default **18080–18088**) are bound to loopback and are only for HAProxy.
- Recordings are written to one shared Docker volume and cleaned up automatically.
- The player page, `/stream.json`, and HLS use viewer Basic Auth. `VIEWER_AUTH=auto` keeps them protected whenever a password exists, and `VIEWER_AUTH=off` always makes playback public. `VIEWER_AUTH_N` sets one container.
- RTMP publishing can require a token (`PUBLISH_TOKEN`) and, optionally, an IP allowlist (`RTMP_PUBLISH_ALLOW`).
- RTMP and publish-check logs are rotated daily and kept for 30 days by default.

## Architecture

```text
Viewer
  https://stream01.example.com/            ─┐
  https://stream01.example.com/live/0.m3u8 ─┼─> HAProxy :HTTPS_PORT
  https://stream01.example.com/healthz     ─┘        │
                                                     └─> http://127.0.0.1:18080 ─> nginx-live-1

Publisher
  rtmp://SERVER:1935/live/0?token=SECRET ────────────────> nginx-live-1  (direct)
```

RTMP is still plaintext. Use a firewall, VPN, or `RTMP_BIND` to keep the RTMP ports private.

`HTTPS_PORT` defaults to 443, so those viewer URLs have no port. Set `HTTPS_PORT=4447` and the same paths are `https://stream01.example.com:4447/`. The player, HLS media, `/stream.json`, `/healthz`, `/stat`, and `/control` all use that port. HAProxy owns the TLS certificates. The stream containers do not listen on `HTTPS_PORT`.

## Stream mapping

| Service | Container | RTMP | Backend HTTP | Stream | HLS |
|---|---|---:|---:|---|---|
| stream-1 | nginx-live-1 | 1935 | 18080 | `0` | `/live/0.m3u8` |
| stream-2 | nginx-live-2 | 1936 | 18081 | `2` | `/live/2.m3u8` |
| stream-3 | nginx-live-3 | 1937 | 18082 | `4` | `/live/4.m3u8` |
| stream-4 | nginx-live-4 | 1938 | 18083 | `6` | `/live/6.m3u8` |
| stream-5 | nginx-live-5 | 1939 | 18084 | `8` | `/live/8.m3u8` |
| stream-6 | nginx-live-6 | 1940 | 18085 | `10` | `/live/10.m3u8` |
| stream-7 | nginx-live-7 | 1941 | 18086 | `12` | `/live/12.m3u8` |
| stream-8 | nginx-live-8 | 1942 | 18087 | `14` | `/live/14.m3u8` |
| stream-9 | nginx-live-9 | 1943 | 18088 | `16` | `/live/16.m3u8` |

These are the defaults from `.env.example`. The backend range starts at 18080 instead of 8080 to avoid the common `127.0.0.1:8080` conflict. Change `RTMP_PORT_1`–`RTMP_PORT_9` or `HTTP_PORT_1`–`HTTP_PORT_9` in `.env` if the host differs, then recreate the containers.

The backend HTTP ports are not viewer URLs. Viewers use the HAProxy vhost. With the default `HTTPS_PORT=443`:

```text
https://stream01.example.com/
https://stream01.example.com/live/0.m3u8
https://stream01.example.com/healthz
```

When `HTTPS_PORT` is another port, include it: `https://stream01.example.com:4447/`.

## Requirements

- Docker Engine with Docker Compose v2.
- HAProxy on the same host, listening on `HTTPS_PORT` (443 by default).
- DNS records for the selected stream hostnames pointing at the HAProxy address. The default is nine.
- HAProxy certificates for those hostnames.

## Quick start

```sh
cp .env.example .env
# Edit .env. Set CONTROL_PASSWORD and PUBLISH_TOKEN before exposing anything.
# Optional: set VIEWER_PASSWORD for a viewer login that is not the admin one.
# Without it, VIEWER_AUTH=auto reuses the admin password for playback.
haproxy/render.sh
docker compose build
docker compose up -d
docker compose ps
```

If `CONTROL_USER` or `CONTROL_PASSWORD` is empty, `/control` returns `404` and `/stat` is reachable only from inside the container. With `VIEWER_AUTH=auto`, playback is protected when either the viewer or the admin password is set, and public when neither is. Set `VIEWER_PASSWORD` for a viewer login that cannot control the stream, or `VIEWER_AUTH=off` to make playback public. If `PUBLISH_TOKEN` is empty, RTMP publishing has no token check. Set the ones you need before exposing the service.

Check a backend directly:

```sh
curl -fsS http://127.0.0.1:18080/healthz
```

Check through HAProxy after its configuration is updated:

```sh
curl -fsS https://stream01.example.com/healthz
```

When `HTTPS_PORT` is not 443, include that port, for example `curl -fsS https://stream01.example.com:4447/healthz`.

## Publish

### OBS

When `PUBLISH_TOKEN` is set, append `?token=<PUBLISH_TOKEN>` to the stream key or the URL. Get the value from `.env`:

```sh
grep '^PUBLISH_TOKEN=' .env
```

Use the matching RTMP port for the stream:

```text
Server:     rtmp://SERVER:1935/live
Stream key: 0?token=SECRET
```

For the second stream:

```text
Server:     rtmp://SERVER:1936/live
Stream key: 2?token=SECRET
```

Continue through stream 9:

| Stream | Server | Stream key |
|---:|---|---|
| 01 | `rtmp://SERVER:1935/live` | `0?token=SECRET` |
| 02 | `rtmp://SERVER:1936/live` | `2?token=SECRET` |
| 03 | `rtmp://SERVER:1937/live` | `4?token=SECRET` |
| 04 | `rtmp://SERVER:1938/live` | `6?token=SECRET` |
| 05 | `rtmp://SERVER:1939/live` | `8?token=SECRET` |
| 06 | `rtmp://SERVER:1940/live` | `10?token=SECRET` |
| 07 | `rtmp://SERVER:1941/live` | `12?token=SECRET` |
| 08 | `rtmp://SERVER:1942/live` | `14?token=SECRET` |
| 09 | `rtmp://SERVER:1943/live` | `16?token=SECRET` |

A key other than the `name` in that container's `config/stream-N.json` is refused. If `PUBLISH_TOKEN` is set and the token is enabled for that stream, a missing or wrong token is also refused. The encoder sees a failed connection, and no HLS playlist is created for the wrong key. Recreate the containers after changing `name`, `PUBLISH_TOKEN`, or `RTMP_PUBLISH_ALLOW`.

The token is enabled for every stream by default. To test with the token on some streams and off on others, set the global default to `0` and override the streams that need it:

```dotenv
PUBLISH_TOKEN_ENABLED=0
PUBLISH_TOKEN_ENABLED_3=1
PUBLISH_TOKEN_ENABLED_4=1
```

Then render and recreate only the affected containers:

```sh
haproxy/render.sh
docker compose up -d nginx-live-3 nginx-live-4
```

Streams 1, 2, and 5-9 keep running and accept the stream name alone. `haproxy/render.sh` prints the streams it left open. The flag is baked into the rendered `compose.yaml`, so editing `.env` alone does nothing until you render again.

Disabling the token does not disable the name check or `RTMP_PUBLISH_ALLOW`. Use it only as a deliberate, temporary test mode.

The viewer never needs `PUBLISH_TOKEN`. Do not add it to `/stream.json`, the player, or any public URL. The token is only checked during the RTMP publish handshake, so turning it on or off for a stream changes nothing for viewers. Playback uses the viewer credentials when they are configured.

### ffmpeg

```sh
ffmpeg -re \
  -f lavfi -i testsrc2=size=1280x720:rate=30 \
  -f lavfi -i sine=frequency=1000:sample_rate=48000 \
  -c:v libx264 -preset veryfast -tune zerolatency -g 60 -b:v 2500k \
  -c:a aac -b:a 128k -ar 48000 \
  -f flv "rtmp://SERVER:1935/live/0?token=SECRET"
```

Add the publisher IP allowlist after you know the source address. Start with `RTMP_PUBLISH_ALLOW=all`, publish once, then check `logs/stream-1/publish.log`. Set one or more addresses:

```dotenv
RTMP_PUBLISH_ALLOW=203.0.113.10,198.51.100.0/24
```

Recreate the containers after changing it. The RTMP server applies `allow publish` rules before it accepts a publisher. Docker-published ports can bypass host firewall rules; use the `DOCKER-USER` chain or a private `RTMP_BIND` address if you need network-level filtering.

## Admin endpoints

`/control` and `/stat` use the admin Basic Auth credentials `CONTROL_USER` and `CONTROL_PASSWORD`. The player page, `/stream.json`, and HLS use `VIEWER_USER` and `VIEWER_PASSWORD`. `VIEWER_AUTH=auto` (the default) reuses the admin account when no viewer password is set, so an existing admin password keeps the player protected. A separate viewer password cannot call `/control`.

`VIEWER_AUTH_N` overrides that one container. `auto` and `on` protect its player and HLS. `off` leaves them public. `/control` and `/stat` stay on the admin account either way. Render again and recreate that container after changing it. `docker compose restart` keeps the previous value.

```dotenv
VIEWER_AUTH=auto
VIEWER_AUTH_1=off
VIEWER_AUTH_2=off
```

`/control` exposes the nginx-rtmp `drop`, `record`, and `redirect` commands. All commands use GET. Every `/control` request must include the custom header `X-Stream-Control: 1`. This prevents a malicious page from triggering a command with the browser's cached Basic Auth credentials. A browser address bar, form, or `<img>` cannot set that header.

Drop the publisher for stream 01:

```sh
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/drop/publisher?app=live&name=0'
```

Drop only the RTMP subscribers, or drop every RTMP client:

```sh
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/drop/subscriber?app=live&name=0'
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/drop/client?app=live&name=0'
```

Start or stop recording:

```sh
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/record/start?app=live&name=0'
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/record/stop?app=live&name=0'
```

Omitting `rec` targets the automatic `record all` recorder. `record/stop` closes the current file; recording resumes on the next publish or when `record_interval` triggers. Use `record/start` to restart it immediately. A named recorder with `record manual;` is only needed if you want independent manual recordings controlled with `rec=<name>`.

Redirect a publisher or its viewers to a new stream name:

```sh
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/redirect/publisher?app=live&name=0&newname=2'
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/redirect/subscriber?app=live&name=0&newname=2'
```

`redirect/publisher` renames the live stream, so its HLS URL and recording filename change. `redirect/subscriber` moves RTMP viewers only; HLS viewers are not RTMP subscriber sessions and must load the new URL themselves.

`drop` and `redirect` also accept optional `addr` and `clientid` filters to target one client. `/control` and `/stat` are rate-limited to 5 requests per minute with a small burst, so repeated requests can return `429`.

Show the RTMP statistics page:

```sh
curl -u admin 'https://stream01.example.com/stat'
```

`curl -u admin` prompts for the password. Each vhost controls and reports only its own stream. The control path format is `/control/<section>/<method>?args`, not `/control?method=...`. `/stat` returns the statistics page as HTML.

If `CONTROL_USER` or `CONTROL_PASSWORD` is empty, `/control` returns `404` and `/stat` is reachable only from inside the container. `/stat` also checks that the Host header is `127.0.0.1` in that mode, so HAProxy traffic cannot reach it even though HAProxy connects from loopback. Recreate the containers after changing credentials:

```sh
docker compose up -d --force-recreate
```

`docker inspect` exposes `CONTROL_PASSWORD`, `VIEWER_PASSWORD`, and `PUBLISH_TOKEN`. To avoid that, use the matching `*_PASSWORD_FILE` or `PUBLISH_TOKEN_FILE` setting with a mounted file or Docker secret.

## HAProxy

HAProxy should terminate TLS on `HTTPS_PORT` and route by hostname to the matching loopback backend:

| Public hostname | Backend |
|---|---|
| `stream01.<domain>` | `127.0.0.1:18080` |
| `stream02.<domain>` | `127.0.0.1:18081` |
| `stream03.<domain>` | `127.0.0.1:18082` |
| `stream04.<domain>` | `127.0.0.1:18083` |
| `stream05.<domain>` | `127.0.0.1:18084` |
| `stream06.<domain>` | `127.0.0.1:18085` |
| `stream07.<domain>` | `127.0.0.1:18086` |
| `stream08.<domain>` | `127.0.0.1:18087` |
| `stream09.<domain>` | `127.0.0.1:18088` |

The table above is the default of nine streams (`HOST_PREFIX=stream`, `DOMAIN=example.com`, HTTP ports 18080–18088). `STREAM_COUNT` selects how many of those streams to run, from 1 to 9. `haproxy/render.sh --container 3` uses 3 for that run. Public names stay `${HOST_PREFIX}01.${DOMAIN}` onward. A production `.env` can set a different prefix and domain, for example `HOST_PREFIX=mcctv` and `DOMAIN=tdoffice.work`, without changing the repository.

The backend uses plain HTTP. No certificate is needed inside the containers. Basic Auth is handled by nginx; HAProxy forwards the `Authorization` header by default, so no HAProxy userlist is required.

HAProxy sets `X-Forwarded-For` through `option forwardfor` in the rendered `defaults` block. nginx trusts that header only from `TRUSTED_PROXY_CIDRS` (default `auto`: loopback plus the container default gateway). That keeps the client IP in the access log and rate-limit buckets. If HAProxy runs in another container or on another host, set its address:

```dotenv
TRUSTED_PROXY_CIDRS=172.18.0.2
```

`auto` reads the default gateway from the container route table, because traffic from the Docker host to a published port keeps the host's source address as the bridge gateway address. That source is trusted, so anything that can already reach the loopback-bound HTTP port from the host can also set `X-Forwarded-For`. RTMP publish checks do not depend on this header, because nginx-rtmp records the TCP peer address.

The rendered frontend also denies every path under `/internal/`, so the publisher callback is not reachable through HAProxy. `HSTS_ENABLED=1` adds `Strict-Transport-Security: max-age=31536000`. It is off by default because `HTTPS_PORT` is often not 443 here. Enable it only when this host owns 443 for these names.

Validate a rendered file before reloading:

```sh
haproxy -c -f haproxy/streams.cfg
```

The template uses syntax from HAProxy 2.6 and later. Check the installed version if a directive is rejected.

When `HTTPS_PORT` is 443 and HAProxy already has a `*:443` frontend, merge the certificates and `use_backend` rules into that frontend instead of creating a second bind. When `HTTPS_PORT` is another port, add the rendered stream frontend on that port and leave the existing `*:443` frontend unchanged. Do not route the stream hostnames on 443 in that case.

[`haproxy/streams.cfg.template`](haproxy/streams.cfg.template) is the only HAProxy template. Render the local files from `.env`:

```sh
haproxy/render.sh
```

That writes `compose.yaml`, `haproxy/streams.cfg`, and `haproxy/certbot.sh` for `STREAM_COUNT` streams. Copy or merge `streams.cfg` into the server's HAProxy config, then reload HAProxy yourself. `render.sh` does not edit `/etc/haproxy/haproxy.cfg`, does not run certbot, and does not reload HAProxy.

```sh
haproxy/render.sh --container 3
docker compose up -d --remove-orphans
```

`--remove-orphans` stops containers that are no longer in the generated file. The same render removes surplus log directories above the new count when they hold only empty log files, and reports any that hold data. See [Logs](#logs). Lowering the count does not change an existing certificate until you review and run the new `haproxy/certbot.sh`.

Port 80 redirects to `HTTPS_PORT` except `/.well-known/acme-challenge/`, which is forwarded to `127.0.0.1:9080` (`ACME_PORT`). When `HTTPS_PORT` is not 443, the redirect keeps the requested host name and adds the port. On a host where Certbot itself binds port 80, do not add that port 80 frontend. Review `haproxy/certbot.sh --help`, then run `sudo haproxy/certbot.sh` after the selected DNS names point at this host. `CERTBOT_EMAIL` is optional. When it is empty, the command uses `--register-unsafely-without-email` and leaves the Let's Encrypt account contact unset. Snap certbot's `snap.certbot.renew.timer` renews the certificate. The deploy hook installed by that command replaces the PEM and reloads HAProxy; the reload does not rewrite the HAProxy config. `.env`, `compose.yaml`, `haproxy/streams.cfg`, and `haproxy/certbot.sh` are not committed.

Use `/healthz` for backend health checks:

```text
GET /healthz
```

Do not use `/stat` for health checks; it requires Basic Auth when credentials are configured.

The player and HLS playlist are served by the same backend, so HAProxy only needs to forward the request. The player uses relative URLs and works unchanged behind HTTPS.

If HAProxy runs in a container instead of on the host, either:

- attach HAProxy to the `nginx-live-net` network and use `nginx-live-1:80` … `nginx-live-9:80`, or
- set `HTTP_BIND=0.0.0.0` in `.env` and point HAProxy at the host gateway.

## Recordings

All nine containers share the `nginx-live-recordings` volume. Each one writes only to its own directory, `/var/rec/stream-1` through `/var/rec/stream-9`. On startup the container creates that directory and gives `/var/rec` to the `nginx` user, including when an older volume was root-owned.

Defaults, all controlled from `.env`:

- `RECORD_ENABLED=1` enables `record all`; set `0` to disable recording and the ffmpeg remux step.
- `record_unique on`
- `RECORD_INTERVAL=1h`
- `RECORD_MAX_SIZE=2048m` (2 GiB)
- After each recording segment closes, ffmpeg remuxes the FLV to MP4 and deletes the FLV when the remux succeeds. A failed remux leaves the FLV until it ages out.
- `recordings-cleanup` runs by default. Every 10 minutes it deletes an FLV that already has an MP4, then deletes files older than `RECORD_RETENTION_HOURS` (default 2). `RECORD_RETENTION_DAYS` is not read.

List recordings:

```sh
docker exec nginx-live-1 ls -lh /var/rec/stream-1
```

or:

```sh
docker run --rm -v nginx-live-recordings:/rec alpine ls -lhR /rec
```

The cleanup container starts with the normal `docker compose up -d`. To pause it:

```sh
docker compose stop recordings-cleanup
```

To remove the volume and all recordings:

```sh
docker compose down -v
```

## Logs

Each stream container writes two files to `$LOG_DIR/stream-N/` on the host. `LOG_DIR` defaults to `./logs`. Set it to an absolute path, such as `/var/log/nginx-live-stream`, to hand the logs to the host logrotate or backup:

- `publish.log` — one line for each accepted or rejected RTMP publish attempt. The second field is the publisher address from nginx-rtmp (`ip%3Aport`).
- `rtmp.log` — one line when an RTMP session closes. The first field is the client IP, followed by `PUBLISH` or `PLAY`, app, stream name, and byte counts.

The `logs-rotate` sidecar runs by default, rotates these files once per day, compresses them, and keeps `LOG_RETENTION_DAYS` (default 30) daily files. HTTP access logs stay on stdout and use Docker's `10m` × `3` rotation.

Find the current publisher IP:

```sh
tail -f logs/stream-1/publish.log
awk '{print $2}' logs/stream-1/publish.log | sed 's/%3A.*//' | sort -u
```

Find the IP in closed RTMP sessions and older rotated logs:

```sh
grep PUBLISH logs/stream-1/rtmp.log
zgrep PUBLISH logs/stream-1/rtmp.log-*.gz
```

The log format deliberately omits `$args`, so a `?token=...` value is never written to `rtmp.log`. `publish.log` also omits the token. Check that the `logs-rotate` container is running:

```sh
docker compose ps logs-rotate
```

`haproxy/render.sh` creates one directory per selected stream before Docker mounts it, so the directory is owned by you and readable without `sudo`. A directory Docker creates itself would be root-owned. Startup then gives the directory to the `nginx` group with mode `0775`, which keeps your ownership.

Lowering `STREAM_COUNT` removes the surplus directories:

- A directory that holds only empty log files is deleted.
- A directory with rotated archives is kept and reported, so audit data is never destroyed silently.
- `haproxy/render.sh --prune-logs` deletes surplus directories regardless.

```sh
haproxy/render.sh --container 3             # keeps logs/stream-4 if it has data
haproxy/render.sh --container 3 --prune-logs # removes it
```

## Security

RTMP is plaintext and has no TLS.

- Publishing requires the stream key in `config/stream-N.json` and, when `PUBLISH_TOKEN` is set, the matching `?token=`. The token is only for publishers. It is never sent to viewers.
- `RTMP_PUBLISH_ALLOW=all` allows any publisher address. After you check `logs/stream-N/publish.log`, set the real publisher IP or CIDR there to restrict publishing.
- Restrict the RTMP ports with a firewall, VPN, or private bind address. Docker-published ports can bypass UFW; use the `DOCKER-USER` chain.
- HAProxy provides HTTPS for the player, `/control`, and `/stat`, and rejects `/internal/` paths.
- Admin Basic Auth (`CONTROL_USER` / `CONTROL_PASSWORD`) protects `/control` and `/stat`. Viewer Basic Auth (`VIEWER_USER` / `VIEWER_PASSWORD`) protects the player, `/stream.json`, and HLS. With `VIEWER_AUTH=auto`, the admin account also protects playback when no viewer password is set.
- `/control` requires `X-Stream-Control: 1` in addition to Basic Auth. This blocks cross-site requests that reuse cached browser credentials.
- `/control` and `/stat` are rate-limited to 5 requests per minute with a small burst. The player page allows 60 requests per second with a burst of 120. `limit_req` runs after `real_ip`, so the limit is per client address, not per HAProxy loopback address. HLS playlist and segment requests are not rate-limited, because a shared viewer network address could otherwise be throttled.
- Without admin credentials, `/control` returns 404 and `/stat` returns 404 for any Host other than `127.0.0.1`, even through HAProxy.
- `/control` exposes `drop`, `record`, and `redirect`. These can disconnect clients, stop the current recording, or rename a live stream. Keep the password strong and use HTTPS.
- `/crossdomain.xml` is not served. The statistics stylesheet is applied on the server and is not a separate URL.
- Do not send Basic Auth over plain HTTP. Keep `HTTP_BIND=127.0.0.1` and publish only through HAProxy on `HTTPS_PORT`.
- `docker inspect` exposes `CONTROL_PASSWORD`, `VIEWER_PASSWORD`, and `PUBLISH_TOKEN`. Use the matching `*_FILE` setting with a mounted file or Docker secret if that matters.
- Passwords are stored as SHA-512 crypt (`$6$`) in a `0640 root:nginx` file.
- Containers drop all capabilities except the seven nginx needs (`CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `KILL`, `NET_BIND_SERVICE`, `SETGID`, `SETUID`), and set `no-new-privileges`, `pids_limit`, `mem_limit`, `cpus`, and a size-limited `/tmp`.
- `RECORD_ENABLED=0` records nothing. Leave recording on for a short MP4 cache. `RECORD_RETENTION_HOURS` (default 2) is how long that cache is kept.

Set `RTMP_BIND` to a private address if publishers are on a VPN:

```dotenv
RTMP_BIND=10.0.0.10
```

## Configuration

Edit `.env`:

```dotenv
RTMP_BIND=0.0.0.0
HTTP_BIND=127.0.0.1

# Publisher token. Append ?token=SECRET to the RTMP stream key.
PUBLISH_TOKEN=
# PUBLISH_TOKEN_FILE=/run/secrets/publish_token
PUBLISH_TOKEN_ENABLED=1
# PUBLISH_TOKEN_ENABLED_3=1
# all, or comma-separated IPs/CIDRs once you know the publisher address.
RTMP_PUBLISH_ALLOW=all

# Host directory for publish.log and rtmp.log, one per stream.
LOG_DIR=./logs

# Viewer Basic Auth for the player, stream.json, and HLS.
# auto reuses the admin account when VIEWER_PASSWORD is empty.
VIEWER_AUTH=auto
# VIEWER_AUTH_1=off
VIEWER_USER=viewer
VIEWER_PASSWORD=

# Admin Basic Auth for /control and /stat.
CONTROL_USER=admin
CONTROL_PASSWORD=
# CONTROL_PASSWORD_FILE=/run/secrets/control_password

LOG_RETENTION_DAYS=30
RECORD_ENABLED=1
RECORD_MAX_SIZE=2048m
RECORD_INTERVAL=1h
RECORD_RETENTION_HOURS=2

# Public names: stream01.example.com through stream09.example.com by default.
DOMAIN=example.com
HOST_PREFIX=stream
# 1 to 9. The default render is the first nine streams.
STREAM_COUNT=9
# Optional. Leave empty to keep the Let's Encrypt account contact unset.
CERTBOT_EMAIL=
ACME_PORT=9080
# Public TLS port. Use 4447 when 443 already serves other sites.
HTTPS_PORT=443
# Leave off unless this host owns 443 for these hostnames.
HSTS_ENABLED=0

STREAM_MEM_LIMIT=1g
STREAM_CPUS=1.0
STREAM_PIDS_LIMIT=256

# Host ports. The container still listens on 1935 and 80.
RTMP_PORT_1=1935
HTTP_PORT_1=18080
```

`RTMP_PORT_2` through `RTMP_PORT_9` default to 1936–1943. `HTTP_PORT_2` through `HTTP_PORT_9` default to 18081–18088. The full list is in `.env.example`.

`.env` is ignored by git. Do not commit real credentials, `compose.yaml`, `haproxy/streams.cfg`, or `haproxy/certbot.sh`.

Changing the stream count, hostnames, ports, `LOG_DIR`, `PUBLISH_TOKEN_ENABLED`, `PUBLISH_TOKEN_ENABLED_N`, `VIEWER_AUTH`, `VIEWER_AUTH_N`, `CONTROL_USER`, `CONTROL_PASSWORD`, or the contents of `CONTROL_PASSWORD_FILE` requires rendering again and recreating the containers. After lowering `STREAM_COUNT`, `--remove-orphans` stops the extra containers and removes their empty log directories:

```sh
haproxy/render.sh
docker compose up -d --force-recreate --remove-orphans
```

Reload HAProxy after a hostname, port, or count change. No image rebuild is required for those changes.

Each container reads its stream name from `config/stream-N.json`, mounted at `/www/stream.json`. The `name` field is the only RTMP key that container accepts. The defaults are `0`, `2`, `4`, `6`, `8`, `10`, `12`, `14`, and `16`. `name` may contain letters, digits, `.`, `_`, and `-`. Reload the page to change the title. Recreate that container after changing `name`:

```sh
docker compose up -d --force-recreate
```

Public hostnames come from `HOST_PREFIX` and `DOMAIN`. `haproxy/render.sh` writes them into `haproxy/streams.cfg`. The stream containers do not terminate TLS.

## Build details

- nginx **1.30.9**
- Alpine **3.24.4**
- nginx-rtmp-module **1.2.2**
- video.js **8.24.2**, vendored locally
- nginx and module source archives are SHA-256 verified in the Dockerfile
- Base images are pinned by digest. Update the digests and the nginx source checksum together when you bump versions.
- The player page is about 745 KB uncompressed and about 217 KB with gzip. `/vendor/` is sent with `max-age` of 30 days and the asset URLs carry `?v=`.

## Rate limits

| Path | Limit | Key |
|---|---|---|
| `/` and the player assets | 60 requests per second, burst 120 | client IP |
| `/control/*` and `/stat` | 5 requests per minute, burst 5 | client IP |
| `/live/*.m3u8` and `/live/*.ts` | no limit | — |

A first page load is 6 requests followed by one HLS request every 2 seconds, so one viewer is far below the limit. The player limit covers shared addresses: 1600 requests from one IP with 16 keep-alive connections to `/` returned 336 `429` responses, while the same load spread over 16 IPs was not limited. A 429 on `/` is the HTML itself being rejected, so the viewer sees a browser error instead of a retry.

Large gzip-compressed assets rarely reach the limit because compressing them is the bottleneck first: 1600 requests for `video.min.js` from one IP peaked at about 21 requests per second on a single worker, below the 60 r/s limit. Raising the limit does not raise that throughput. `worker_processes` is `1`, which caps total CPU-bound response rate; increase it if you serve many simultaneous first-time viewers.

## Troubleshooting

**HLS returns 404**

The playlist only exists after a publisher connects with the stream key in that container's `config/stream-N.json`. A different key is refused and does not create a playlist. Publish first, then request `/live/<name>.m3u8`.

**`docker compose ps` shows a container restarting**

Check the logs:

```sh
docker compose logs --tail=100 nginx-live-1
```

**Port already in use**

Another service is using one of the configured RTMP or HTTP ports (1935–1943 and 18080–18088 by default). Change `RTMP_PORT_*` or `HTTP_PORT_*` in `.env`, or stop the conflicting service. Recreate the containers after changing ports, and run `haproxy/render.sh` if an HTTP port changed.

**Recordings are not writable**

Restart the stream containers. Startup creates `/var/rec/stream-N` and gives `/var/rec` to the `nginx` user. To discard the volume and start empty:

```sh
docker compose down -v
docker compose up -d
```

This deletes existing recordings.

**HAProxy returns 503**

Check the matching backend directly:

```sh
curl -v http://127.0.0.1:18080/healthz
```

If that fails, check the container health and logs.

**Video does not autoplay**

Browsers allow muted autoplay but may still block playback in some configurations. Press the play button.

**`/control` returns 404**

`CONTROL_USER` or `CONTROL_PASSWORD` is empty, or the containers have not been recreated after the `.env` change. Check the container environment:

```sh
docker compose exec nginx-live-1 env | grep CONTROL_
```

Then recreate the containers:

```sh
docker compose up -d --force-recreate
```

**`/control` returns 403**

The request is missing `X-Stream-Control: 1`. Add the header:

```sh
curl -u admin -H 'X-Stream-Control: 1' \
  'https://stream01.example.com/control/drop/publisher?app=live&name=0'
```

**`/` or `/live/*.m3u8` returns 401**

`VIEWER_PASSWORD` is set, or `VIEWER_AUTH=auto` reused the admin password. Use the viewer credentials, set a separate `VIEWER_PASSWORD`, or set `VIEWER_AUTH=off` for a public player.

**`/control` or `/stat` returns 401**

Admin Basic Auth is enabled. Use `curl -u admin ...` and enter the password, or use the browser password prompt. If the password was changed, recreate the containers.

**`/stat` returns 404 or 403**

A 404 means the Host header was not `127.0.0.1`, so `/stat` is reachable only from inside the container. That is expected when admin credentials are empty. A 403 means the request reached the allowlist from a non-loopback address. When credentials are set, `/stat` needs admin Basic Auth.

**A request returns 429**

`/control` and `/stat` allow 5 requests per minute with a burst of 5. The player page allows 60 requests per second with a burst of 120. HLS playlist and segment requests are not limited. Wait, or raise `limit_req` in `nginx.conf` and rebuild.

**The publisher is refused**

Check `logs/stream-N/publish.log`. A `403` means the name or `PUBLISH_TOKEN` was wrong. A connection that closes without a `publish.log` line means the `RTMP_PUBLISH_ALLOW` rule rejected the publisher address. A valid line has the client address in the second field. Set `RTMP_PUBLISH_ALLOW` to that address or CIDR, then recreate.
