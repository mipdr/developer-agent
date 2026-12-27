FROM node:24-bookworm-slim

# git + GitHub CLI (the Agent SDK bundles its own Claude Code binary, so no separate install)
RUN apt-get update \
  && apt-get install -y --no-install-recommends git curl ca-certificates \
  && mkdir -p -m 755 /etc/apt/keyrings \
  && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list \
  && apt-get update && apt-get install -y --no-install-recommends gh \
  && rm -rf /var/lib/apt/lists/*

# Non-root user: the base image already owns uid/gid 1000 as `node`, so rename it.
# Pre-create .claude and /data so fresh named volumes mounted there are writable.
RUN groupmod -n claude node \
  && usermod -l claude -d /home/claude -m node \
  && install -d -o claude -g claude /home/claude/.claude /data

WORKDIR /app
COPY package.json package-lock.json* ./
# npm installs both the glibc and musl builds of Claude Code (~300 MB each); Debian
# only needs glibc. Delete in the same layer, or the space is not reclaimed.
RUN npm ci --omit=dev \
  && rm -rf node_modules/@anthropic-ai/claude-agent-sdk-linux-*-musl \
  && npm cache clean --force

COPY . .

COPY entrypoint.sh /entrypoint.sh
# COPY keeps host file modes, so make sure `claude` can read the source. /app stays
# root-owned so the agent can't modify the bot. Skip node_modules: touching it would
# store a second copy in a new layer.
RUN chmod 755 /entrypoint.sh \
  && chmod -R a+rX src package.json tsconfig.json

# /app is not writable, so keep state outside it
ENV STATE_FILE=/data/state.json

# Switch to non-root user
USER claude

ENTRYPOINT ["/entrypoint.sh"]
