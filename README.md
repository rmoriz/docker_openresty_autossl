# openresty_autossl

A Docker image that combines [lua-resty-auto-ssl](https://github.com/auto-ssl/lua-resty-auto-ssl)
with [OpenResty](https://github.com/openresty/docker-openresty): certificates
are requested from Let's Encrypt on the first TLS handshake for a domain and
renewed in the background. Common practices of the official nginx image
(`/certificates` volume, `nginx` user, default vhost) are kept.

Prebuilt images are available at
[rmoriz/openresty_autossl on Docker Hub](https://hub.docker.com/r/rmoriz/openresty_autossl/).
Build locally if you want the versions from this Dockerfile.

## Build

```shell
docker build -t openresty_autossl .
```

The build is reproducible and pinned:

| Component           | Version / ref (Dockerfile `ARG`)                    |
| ------------------- | --------------------------------------------------- |
| OpenResty           | `1.31.9.1-1-alpine` (Alpine 3.24.3)                   |
| lua-resty-auto-ssl  | `d9146ae` (upstream master)                           |
| lua-resty-http      | `0.18.0`                                              |
| LuaRocks            | `3.13.0` (build tool, installed)                      |

lua-resty-auto-ssl has no release since 0.13.1 (2019), so the image builds the
current master. To pick up newer upstream commits:

```shell
git ls-remote https://github.com/auto-ssl/lua-resty-auto-ssl.git HEAD
# -> put the SHA into LUA_RESTY_AUTO_SSL_COMMIT in the Dockerfile
```

## Usage

```shell
docker run \
  -d \
  -p 80:80 \
  -p 443:443 \
  -v certificates:/certificates \
  rmoriz/openresty_autossl
```

- `/certificates` holds the issued certificates and the auto-ssl state. Always
  mount a volume there, otherwise every container restart starts from scratch
  and burns Let's Encrypt rate limits.
- The nginx configuration ships inside the image. To add vhosts, mount files
  into `/usr/local/openresty/nginx/conf.d/` — do not mount over
  `/usr/local/openresty/nginx/conf/`, that hides `nginx.conf`, `auto-ssl.conf`
  and `mime.types`.
- Ports: `80` answers the ACME HTTP-01 challenge, `443` serves the dynamically
  issued certificates, `127.0.0.1:8999` is the internal hook server.

`auto-ssl.conf` currently allows every SNI domain. For anything reachable from
the internet, restrict `allow_domain` to your own zones.

## Caveats

- **lua-resty-auto-ssl is effectively unmaintained.** Last release was 0.13.1 in
  2019; master only carries small fixes. The ACME client it shells out to is
  the bundled `dehydrated` 0.6.5 from the same era.
- **OCSP is gone at Let's Encrypt.** The responders were switched off on
  2025-08-06 and certificates no longer carry OCSP URLs, so stapling is a no-op.
  lua-resty-auto-ssl still queries OCSP on every handshake and fails; that
  expected failure is logged at `ngx.INFO` (see `auto-ssl.conf`).
- The image is built on `openresty/openresty:alpine`, not `alpine-fat`; the
  compiler, Perl and opm/resty tooling are not installed. `resty` and `opm` ship
  with OpenResty but are Perl scripts and therefore do not run here.
- Certificates are issued inline during the TLS handshake, which means the first
  request per domain waits for the ACME round trip.

## Thanks

- https://github.com/msumpter/docker-lua-resty-auto-ssl
- https://github.com/TheRightPlace/docker-lua-resty-auto-ssl
