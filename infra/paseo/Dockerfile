ARG PASEO_TAG=0.22.4
FROM ghcr.io/getpaseo/paseo:${PASEO_TAG}
USER root
RUN sed -i "s@http://deb.debian.org@https://deb.debian.org@g" /etc/apt/sources.list.d/debian.sources && apt-get update && apt-get install -y --no-install-recommends \
    git gh openssh-client python3 python3-venv iproute2 nftables ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && npm install -g @openai/codex@0.180.0 @anthropic-ai/claude-code@2.1.358 "opencode-linux-$(node -p process.arch)@1.19.6" \
    && install -m 755 "$(npm root -g)/opencode-linux-$(node -p process.arch)/bin/opencode" /usr/local/bin/opencode \
    && npm uninstall -g "opencode-linux-$(node -p process.arch)" && npm cache clean --force \
    && gosu paseo sh -ec "node --version && claude --version && opencode --version && codex --version && gh --version"
COPY --chmod=755 start.sh /usr/local/bin/paseo-network
ENTRYPOINT ["/usr/bin/tini","--","/usr/local/bin/paseo-network"]
COPY --chmod=755 agent /opt/pilot/agent
RUN cd /opt/pilot && for name in codex claude opencode; do \
      test -x "/usr/local/bin/$name" && ln -s agent "$name" || exit 1; done
ENV PATH="/opt/pilot:${PATH}"
