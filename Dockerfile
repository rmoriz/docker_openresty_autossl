FROM openresty/openresty:1.31.9.1-1-alpine-fat

ARG LUA_RESTY_AUTO_SSL_VERSION="0.13.1"
ARG LUA_RESTY_HTTP_VERSION="0.18.0"

# lua-resty-auto-ssl vendors sockproc (unmaintained since 2019, it declares a
# callback as `void proc_exit()`), which no longer compiles in the C23 default
# mode of GCC 15. So a temporary compiler wrapper builds it in C17 mode and is
# removed again after the Lua modules are installed.
RUN apk add --no-cache \
      bash \
      coreutils \
      curl \
      diffutils \
      grep \
      openssl \
      sed \
    && printf '#!/bin/sh\nexec /usr/bin/gcc -std=gnu17 -Wno-error=incompatible-pointer-types "$@"\n' > /usr/local/bin/gcc \
    && chmod +x /usr/local/bin/gcc \
    && luarocks install lua-resty-http "$LUA_RESTY_HTTP_VERSION" \
    && luarocks install lua-resty-auto-ssl "$LUA_RESTY_AUTO_SSL_VERSION" \
    && rm /usr/local/bin/gcc \
    && addgroup -S nginx \
    && adduser -D -S -h /var/cache/nginx -s /sbin/nologin -G nginx nginx \
    && mkdir -p /certificates \
    && openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 \
       -subj '/CN=sni-support-required-for-valid-ssl' \
       -keyout /certificates/resty-auto-ssl-fallback.key \
       -out /certificates/resty-auto-ssl-fallback.crt \
    && chown -R nginx:nginx /certificates \
    && ln -s /usr/local/openresty/nginx/logs/ /var/log/nginx

USER nginx

# customized nginx.conf based on nginx's image default
# and lua-resty-auto-ssl example:
#
COPY nginx.conf /usr/local/openresty/nginx/conf/nginx.conf
COPY auto-ssl.conf /usr/local/openresty/nginx/conf/auto-ssl.conf

# vhost default as defined in the nginx docker container
#
COPY nginx.vh.default.conf /usr/local/openresty/nginx/conf.d/default.conf

VOLUME /certificates /usr/local/openresty/nginx

USER root

EXPOSE 80 443

ENTRYPOINT ["/usr/local/openresty/nginx/sbin/nginx", "-g", "daemon off;"]
