#!/usr/bin/env bash
# =============================================================================
# EC2 Bootstrap: GitHub + Claude Code Setup
# =============================================================================
# Usage:
#   1. Edit the CONFIG section below with your values
#   2. Run: bash setup-ec2.sh
#
# Tested on: Ubuntu 22.04 LTS / 24.04 LTS (x86_64 and ARM/Graviton)
# =============================================================================

set -euo pipefail

# =============================================================================
# CONFIG — Edit these before running
# =============================================================================
GIT_NAME="Jiming Chen"
GIT_EMAIL="jjchen256@gmail.com"
GIT_DEFAULT_BRANCH="main"

# SSH key for GitHub? (yes/no)
# If yes: generates a new key and prints it — paste it into GitHub Settings > SSH Keys
# If no:  skips SSH setup (use HTTPS for git remotes instead)
SETUP_SSH_KEY="yes"

# Optional: repos to clone after setup (space-separated, SSH or HTTPS URLs)
# e.g. "git@github.com:you/repo1.git git@github.com:you/repo2.git"
CLONE_REPOS=""

# Optional: extra apt packages to install (space-separated)
EXTRA_PACKAGES=""
# =============================================================================

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
log()  { echo -e "${GREEN}[setup]${NC} $*"; }
warn() { echo -e "${YELLOW}[warn]${NC}  $*"; }
step() { echo -e "\n${BLUE}━━━ $* ${NC}"; }

# ── System update ─────────────────────────────────────────────────────────────
step "Updating system packages"
sudo apt-get update -qq
sudo apt-get upgrade -y -qq
sudo apt-get install -y -qq \
  git curl wget unzip ripgrep build-essential \
  ca-certificates gnupg lsb-release \
  ${EXTRA_PACKAGES}
log "System packages installed"

# ── Git config ────────────────────────────────────────────────────────────────
step "Configuring Git"
git config --global user.name  "$GIT_NAME"
git config --global user.email "$GIT_EMAIL"
git config --global init.defaultBranch "$GIT_DEFAULT_BRANCH"
git config --global core.editor "vim"
git config --global pull.rebase false
git config --global color.ui auto
log "Git configured for $GIT_NAME <$GIT_EMAIL>"

# ── SSH key for GitHub ────────────────────────────────────────────────────────
if [[ "$SETUP_SSH_KEY" == "yes" ]]; then
  step "Generating SSH key for GitHub"
  SSH_KEY="$HOME/.ssh/id_ed25519"

  if [[ -f "$SSH_KEY" ]]; then
    warn "SSH key already exists at $SSH_KEY — skipping generation"
  else
    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"
    ssh-keygen -t ed25519 -C "$GIT_EMAIL" -f "$SSH_KEY" -N ""
    log "SSH key generated"
  fi

  ssh-keyscan -H github.com >> "$HOME/.ssh/known_hosts" 2>/dev/null
  chmod 600 "$HOME/.ssh/known_hosts"

  echo ""
  echo -e "${YELLOW}╔══════════════════════════════════════════════════════╗${NC}"
  echo -e "${YELLOW}║  ACTION REQUIRED — Add this key to GitHub            ║${NC}"
  echo -e "${YELLOW}║  github.com → Settings → SSH and GPG keys → New key  ║${NC}"
  echo -e "${YELLOW}╚══════════════════════════════════════════════════════╝${NC}"
  echo ""
  cat "$SSH_KEY.pub"
  echo ""
  read -rp "Press Enter once you've added the key to GitHub..."

  log "Testing GitHub SSH connection..."
  if ssh -T git@github.com 2>&1 | grep -q "successfully authenticated"; then
    log "GitHub SSH connection verified!"
  else
    warn "Could not verify GitHub connection — double-check the key was added"
  fi
fi

# ── Claude Code ───────────────────────────────────────────────────────────────
step "Installing Claude Code (native installer)"
curl -fsSL https://claude.ai/install.sh | bash

export PATH="$HOME/.local/bin:$PATH"

for RC in "$HOME/.bashrc" "$HOME/.zshrc"; do
  if [[ -f "$RC" ]]; then
    if ! grep -q '.local/bin' "$RC" 2>/dev/null; then
      echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$RC"
    fi
  fi
done

if command -v claude &>/dev/null; then
  CLAUDE_VER=$(claude --version 2>/dev/null || echo "installed")
  log "Claude Code installed: $CLAUDE_VER"
else
  warn "claude not found in PATH — you may need to run: source ~/.bashrc"
fi

# ── Clone repos ───────────────────────────────────────────────────────────────
if [[ -n "$CLONE_REPOS" ]]; then
  step "Cloning repositories"
  mkdir -p "$HOME/code"
  cd "$HOME/code"
  for REPO in $CLONE_REPOS; do
    REPO_NAME=$(basename "$REPO" .git)
    if [[ -d "$REPO_NAME" ]]; then
      warn "$REPO_NAME already exists — skipping"
    else
      git clone "$REPO" && log "Cloned $REPO_NAME"
    fi
  done
fi

# ── Shell aliases ─────────────────────────────────────────────────────────────
step "Adding shell aliases"
ALIASES='
# --- added by setup-ec2.sh ---
alias ll="ls -lahF --color=auto"
alias gs="git status"
alias gp="git pull"
alias gc="git commit"
alias gl="git log --oneline --graph --decorate -20"
alias ..="cd .."
alias c="claude"
'
if ! grep -q 'added by setup-ec2.sh' "$HOME/.bashrc" 2>/dev/null; then
  echo "$ALIASES" >> "$HOME/.bashrc"
  log "Aliases added to ~/.bashrc"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
step "Setup complete!"
echo ""
echo -e "  ${GREEN}✓${NC}  Git configured for ${YELLOW}$GIT_NAME <$GIT_EMAIL>${NC}"
[[ "$SETUP_SSH_KEY" == "yes" ]] && \
echo -e "  ${GREEN}✓${NC}  GitHub SSH key ready"
command -v claude &>/dev/null && \
echo -e "  ${GREEN}✓${NC}  Claude Code installed  (run: ${YELLOW}claude${NC})"
[[ -n "$CLONE_REPOS" ]] && \
echo -e "  ${GREEN}✓${NC}  Repos cloned to ~/code/"
echo ""
echo -e "  ${BLUE}Next:${NC} run ${YELLOW}source ~/.bashrc${NC} then ${YELLOW}claude${NC} to authenticate"
echo ""