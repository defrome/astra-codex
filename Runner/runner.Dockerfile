FROM node:22-bookworm-slim

RUN groupadd --gid 10001 astra \
    && useradd --uid 10001 --gid 10001 --create-home --home-dir /codex-home astra \
    && npm install --global @openai/codex@0.144.0 \
    && npm cache clean --force

ENV HOME=/codex-home
WORKDIR /workspace
USER 10001:10001

ENTRYPOINT ["codex"]
