FROM ubuntu:24.04 AS builder

ARG DEB=nowledge-mem.deb
COPY ${DEB} /tmp/nm.deb

RUN apt-get update && \
    apt-get install -y --no-install-recommends zstd && \
    dpkg -X /tmp/nm.deb /opt/nm-extract && \
    cd "/opt/nm-extract/usr/lib/Nowledge Mem/_up_/" && \
    tar --zstd -xf python-runtime.tar.zst && \
    rm python-runtime.tar.zst && \
    mv python-standalone /opt/python-standalone && \
    rm -rf /tmp/nm.deb /opt/nm-extract


FROM ubuntu:24.04

RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates curl tini && \
    rm -rf /var/lib/apt/lists/*

COPY --from=builder /opt/python-standalone /opt/nowledge-mem/python-standalone

RUN printf '%s\n' \
    '#!/bin/bash' \
    'P=/opt/nowledge-mem/python-standalone' \
    'export PYTHONPATH="$P/app/src:$PYTHONPATH"' \
    'export LD_LIBRARY_PATH="$P/python/lib:$LD_LIBRARY_PATH"' \
    'export PATH="$P/python/bin:$PATH"' \
    'exec "$P/python/bin/python3" -m nowledge_graph_server.ncli "$@"' \
    > /usr/local/bin/nmem && \
    chmod +x /usr/local/bin/nmem

ENV HOME=/lzcapp/var/data-dir
WORKDIR /lzcapp/var/data-dir

EXPOSE 14242

HEALTHCHECK --interval=10s --timeout=5s --start-period=180s --retries=30 \
    CMD curl -fsS http://127.0.0.1:14242/openapi.json >/dev/null || exit 1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/nmem"]
CMD ["serve", "--host", "0.0.0.0", "--port", "14242"]
