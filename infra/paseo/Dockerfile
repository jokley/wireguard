ARG PASEO_TAG=latest
FROM ghcr.io/getpaseo/paseo:${PASEO_TAG}
USER root
RUN apt-get update && apt-get install -y --no-install-recommends \
    git gh openssh-client python3 python3-venv iproute2 nftables ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && npm install -g @openai/codex && npm cache clean --force \
    && node --version && codex --version && gh --version
COPY --chmod=755 start.sh /usr/local/bin/paseo-network
ENTRYPOINT ["/usr/bin/tini","--","/usr/local/bin/paseo-network"]
