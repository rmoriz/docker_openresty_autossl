# openresty_autossl

A Docker image that combines [lua-resty-auto-ssl](https://github.com/auto-ssl/lua-resty-auto-ssl)
with [OpenResty](https://github.com/openresty/docker-openresty): certificates
are requested from Let's Encrypt on the first TLS handshake for a domain and
renewed in the background. Common practices of the official nginx image
(`/certificates` volume, `nginx` user, default vhost) are kept.

Prebuilt multi-arch images (`linux/amd64`, `linux/arm64`) are published to
[ghcr.io/rmoriz/openresty_autossl](https://github.com/rmoriz/docker_openresty_autossl/pkgs/container/openresty_autossl);
[rmoriz/openresty_autossl on Docker Hub](https://hub.docker.com/r/rmoriz/openresty_autossl/)
is updated manually from the same tree. Build locally if you want the versions
from this Dockerfile.

## Build

```shell
docker build -t openresty_autossl .
```

The build is reproducible and pinned:

| Component           | Version / ref (Dockerfile `ARG`)                    |
| ------------------- | --------------------------------------------------- |
| OpenResty           | `1.31.9.1-1-alpine` (Alpine 3.24.3)                   |
| lua-resty-auto-ssl  | `e1222b2` (rmoriz fork, `stack/17-retire-openresty-1.13`) |
| lua-resty-http      | `0.18.0`                                              |
| dehydrated          | `0.7.2` (`fcca67b`, fetched by the library's Makefile) |
| LuaRocks            | `3.13.0` (build tool, installed)                      |

lua-resty-auto-ssl has no release since 0.13.1 (2019). The image builds the
`stack/17-retire-openresty-1.13` branch of
[rmoriz/lua-resty-auto-ssl](https://github.com/rmoriz/lua-resty-auto-ssl), the
head of a patch stack that carries the unmerged fixes and refreshed dependency
pins on top of upstream master. The Dockerfile pins the branch head by commit;
to move it:

```shell
git ls-remote --heads https://github.com/rmoriz/lua-resty-auto-ssl.git \
  'refs/heads/stack/*' | sort -t/ -k4 -V | tail -1
# -> put the SHA into LUA_RESTY_AUTO_SSL_COMMIT in the Dockerfile
```

## Publishing

GitHub Actions (`.github/workflows/build.yml`) builds `linux/amd64` and
`linux/arm64` on every push to `master`, on `v*` tags and on manual dispatch,
and pushes to GHCR; pull requests only build. Tags are `latest` and `YYYYMMDD`
on the default branch, the git tag name for tags, and `sha-<short>` for every
build.

Docker Hub no longer has automated builds. Manual releases mirror the GHCR tags
(`latest`, `YYYYMMDD`, `sha-<short>`) and carry the same labels:

```shell
REV=$(git rev-parse HEAD)
docker buildx build --platform linux/amd64,linux/arm64 \
  -t rmoriz/openresty_autossl:latest \
  -t "rmoriz/openresty_autossl:$(date +%Y%m%d)" \
  -t "rmoriz/openresty_autossl:sha-$(git rev-parse --short=7 HEAD)" \
  --label org.opencontainers.image.title=openresty_autossl \
  --label org.opencontainers.image.source=https://github.com/rmoriz/docker_openresty_autossl \
  --label org.opencontainers.image.revision="$REV" \
  --label org.opencontainers.image.licenses=MIT \
  --provenance=true --sbom=true --push .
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

- **lua-resty-auto-ssl is effectively unmaintained upstream.** Last release was
  0.13.1 in 2019. This image builds the head of the rmoriz fork's patch stack
  (`stack/17-retire-openresty-1.13`), which collects the unmerged fixes
  (renewal isolation, atomic storage, hardened hook authentication, build
  toolchain) on top of upstream master. The ACME client is dehydrated 0.7.2,
  fetched by the library's Makefile at build time.
- **OCSP is gone at Let's Encrypt.** The responders were switched off on
  2025-08-06 and certificates no longer carry OCSP URLs. The library detects
  that and skips stapling without an error per handshake;
  `ocsp_stapling_error_level` is kept at `ngx.INFO` for CAs whose advertised
  responder fails (see `auto-ssl.conf`).
- The image is built on `openresty/openresty:alpine`, not `alpine-fat`; the
  compiler, Perl and opm/resty tooling are not installed. `resty` and `opm` ship
  with OpenResty but are Perl scripts and therefore do not run here.
- Certificates are issued inline during the TLS handshake, which means the first
  request per domain waits for the ACME round trip.

## Thanks

- https://github.com/msumpter/docker-lua-resty-auto-ssl
- https://github.com/TheRightPlace/docker-lua-resty-auto-ssl
