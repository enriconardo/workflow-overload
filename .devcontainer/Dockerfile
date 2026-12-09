# The image of workflow-overload's dev container: what the checks need (bash,
# git, python3, shellcheck), ssh for git and server/deploy.sh, and Claude Code.
# Ubuntu 24.04, as CI: the same python3 and shellcheck.
FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

# bash, git, curl and openssh-client come with the base image.
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 shellcheck \
    && rm -rf /var/lib/apt/lists/*

# GitHub's host keys, pinned, so the first git fetch asks nothing.
COPY ssh_known_hosts /etc/ssh/ssh_known_hosts

USER vscode

# The folders the named volumes mount on, made here so that they belong to
# vscode, not root: a new volume takes their owner and mode.
RUN mkdir -p ~/.claude ~/.config/overload-admin ~/.local/share/overload-admin \
    && chmod 700 ~/.config/overload-admin ~/.local/share/overload-admin

# Claude Code, with its config (login and .claude.json included) in the named
# volume on ~/.claude. It updates with the image, not by itself.
ENV CLAUDE_CONFIG_DIR=/home/vscode/.claude \
    DISABLE_AUTOUPDATER=1 \
    PATH=/home/vscode/.local/bin:${PATH}
RUN curl -fsSL https://claude.ai/install.sh | bash -s stable \
    && claude --version
