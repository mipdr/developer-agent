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
# Pre-create .claude so a fresh named volume mounted there is writable.
RUN groupmod -n claude node \
  && usermod -l claude -d /home/claude -m node \
  && install -d -o claude -g claude /home/claude/.claude

WORKDIR /app
COPY package.json package-lock.json* ./
# npm installs both the glibc and musl builds of Claude Code (~300 MB each); Debian
# only needs glibc. Delete in the same layer, or the space is not reclaimed.
RUN npm ci --omit=dev \
  && rm -rf node_modules/@anthropic-ai/claude-agent-sdk-linux-*-musl \
  && npm cache clean --force

COPY . .

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Only the directory itself needs to be writable (default state.json location).
# A recursive chown would store a second copy of node_modules in a new layer.
RUN chown claude:claude /app

# Switch to non-root user
USER claude

ENTRYPOINT ["/entrypoint.sh"]
