FROM openresty/openresty:1.31.9.1-1-alpine

# lua-resty-auto-ssl has not had a release since 2019, so build the current
# master. Update with:
#   git ls-remote https://github.com/auto-ssl/lua-resty-auto-ssl.git HEAD
ARG LUA_RESTY_AUTO_SSL_COMMIT="d9146aeaf55cce437c40a6474edacd0eeb910eb1"

ARG LUA_RESTY_HTTP_VERSION="0.18.0"
ARG LUAROCKS_VERSION="3.13.0"

# LuaRocks, the Lua modules and the C helpers vendored by lua-resty-auto-ssl
# (shell-games, sockproc) are built here; the toolchain is removed afterwards.
#
# sockproc (unmaintained since 2019) declares a signal handler as
# `void proc_exit()`, which no longer compiles in the C23 default mode of GCC
# 15. A temporary compiler wrapper builds it in C17 mode.
#
# wget is a build dependency because LuaRocks shells out to wget, and the
# BusyBox applet in the Alpine base image does not understand its flags.
RUN apk add --no-cache --virtual .build-deps \
      build-base \
      linux-headers \
      perl-dev \
      unzip \
      wget \
    && apk add --no-cache \
      bash \
      coreutils \
      curl \
      diffutils \
      grep \
      openssl \
      sed \
    && printf '#!/bin/sh\nexec /usr/bin/gcc -std=gnu17 -Wno-error=incompatible-pointer-types "$@"\n' > /usr/local/bin/gcc \
    && chmod +x /usr/local/bin/gcc \
    && curl -fsSL "https://luarocks.github.io/luarocks/releases/luarocks-${LUAROCKS_VERSION}.tar.gz" -o /tmp/luarocks.tar.gz \
    && tar -xzf /tmp/luarocks.tar.gz -C /tmp \
    && cd "/tmp/luarocks-${LUAROCKS_VERSION}" \
    && ./configure \
         --prefix=/usr/local/openresty/luajit \
         --with-lua=/usr/local/openresty/luajit \
         --with-lua-include=/usr/local/openresty/luajit/include/luajit-2.1 \
    && make build \
    && make install \
    && luarocks install lua-resty-http "$LUA_RESTY_HTTP_VERSION" \
    && curl -fsSL "https://github.com/auto-ssl/lua-resty-auto-ssl/archive/${LUA_RESTY_AUTO_SSL_COMMIT}.tar.gz" -o /tmp/auto-ssl.tar.gz \
    && tar -xzf /tmp/auto-ssl.tar.gz -C /tmp \
    && cd "/tmp/lua-resty-auto-ssl-${LUA_RESTY_AUTO_SSL_COMMIT}" \
    && luarocks make lua-resty-auto-ssl-git-1.rockspec \
    && cd / \
    && rm -rf /tmp/luarocks* /tmp/auto-ssl.tar.gz "/tmp/lua-resty-auto-ssl-${LUA_RESTY_AUTO_SSL_COMMIT}" /usr/local/bin/gcc \
    && apk del .build-deps \
    && addgroup -S nginx \
    && adduser -D -S -h /var/cache/nginx -s /sbin/nologin -G nginx nginx \
    && mkdir -p /certificates \
    && openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 \
       -subj '/CN=sni-support-required-for-valid-ssl' \
       -keyout /certificates/resty-auto-ssl-fallback.key \
       -out /certificates/resty-auto-ssl-fallback.crt \
    && chown -R nginx:nginx /certificates \
    && ln -s /usr/local/openresty/nginx/logs/ /var/log/nginx

# LuaRocks tree is not part of OpenResty's default package.path
ENV LUA_PATH="/usr/local/openresty/site/lualib/?.ljbc;/usr/local/openresty/site/lualib/?/init.ljbc;/usr/local/openresty/lualib/?.ljbc;/usr/local/openresty/lualib/?/init.ljbc;/usr/local/openresty/site/lualib/?.lua;/usr/local/openresty/site/lualib/?/init.lua;/usr/local/openresty/lualib/?.lua;/usr/local/openresty/lualib/?/init.lua;./?.lua;/usr/local/openresty/luajit/share/luajit-2.1/?.lua;/usr/local/share/lua/5.1/?.lua;/usr/local/share/lua/5.1/?/init.lua;/usr/local/openresty/luajit/share/lua/5.1/?.lua;/usr/local/openresty/luajit/share/lua/5.1/?/init.lua"
ENV LUA_CPATH="/usr/local/openresty/site/lualib/?.so;/usr/local/openresty/lualib/?.so;./?.so;/usr/local/lib/lua/5.1/?.so;/usr/local/openresty/luajit/lib/lua/5.1/?.so;/usr/local/lib/lua/5.1/loadall.so;/usr/local/openresty/luajit/lib/lua/5.1/?.so"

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
