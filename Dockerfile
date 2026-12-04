FROM ubuntu:26.04

WORKDIR /work

COPY scripts ./scripts
COPY bundles ./bundles
COPY admin_simple.ini ./
COPY tests ./tests

# System packages and the steam user only; game files are installed into the
# /opt/steamcmd volume on first start by docker-entrypoint.sh.
RUN chmod +x scripts/*.sh tests/*.sh tests/stubs/* \
    && scripts/install_l4d2_server.sh --deps-only \
    && rm -rf /var/lib/apt/lists/*

VOLUME /opt/steamcmd

EXPOSE 27015/tcp 27015/udp 27020/tcp 27020/udp

ENTRYPOINT ["/work/scripts/docker-entrypoint.sh"]
