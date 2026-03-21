#!/usr/bin/env bash
# start-obsidian-mcp.sh
# Starts obsidian-mcp behind mcp-proxy so Langdock can reach it via SSE/HTTP.
#
# Usage:
#   ./start-obsidian-mcp.sh
#
# Prerequisites:
#   pip install obsidian-mcp   (or: pipx install obsidian-mcp)
#   pip install mcp-proxy      (or: pipx install mcp-proxy)
#
# Environment variables (set below or export before running):
#   OBSIDIAN_VAULT_PATH  — absolute path to your Obsidian vault inside OneDrive
#   MCP_PROXY_PORT       — port for the SSE/HTTP endpoint (default: 8080)

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────
# Update this to your vault path inside the OneDrive sync folder.
# macOS example: ~/Library/CloudStorage/OneDrive-Personal/ObsidianVault
# Windows (WSL): /mnt/c/Users/<you>/OneDrive/ObsidianVault
export OBSIDIAN_VAULT_PATH="${OBSIDIAN_VAULT_PATH:-$HOME/Library/CloudStorage/OneDrive-Personal/Obsidian/GTD-SecondBrain}"

MCP_PROXY_PORT="${MCP_PROXY_PORT:-8080}"

# ── Preflight checks ────────────────────────────────────────────────
if [ ! -d "$OBSIDIAN_VAULT_PATH" ]; then
  echo "ERROR: Vault not found at $OBSIDIAN_VAULT_PATH"
  echo "Set OBSIDIAN_VAULT_PATH to your Obsidian vault inside OneDrive."
  exit 1
fi

if ! command -v mcp-proxy &>/dev/null; then
  echo "ERROR: mcp-proxy not found. Install with: pip install mcp-proxy"
  exit 1
fi

if ! command -v obsidian-mcp &>/dev/null && ! python -c "import obsidian_mcp" &>/dev/null 2>&1; then
  echo "ERROR: obsidian-mcp not found. Install with: pip install obsidian-mcp"
  exit 1
fi

# ── Start ────────────────────────────────────────────────────────────
echo "Starting obsidian-mcp server..."
echo "  Vault:  $OBSIDIAN_VAULT_PATH"
echo "  Port:   $MCP_PROXY_PORT"
echo "  SSE:    http://localhost:$MCP_PROXY_PORT/sse"
echo ""
echo "To expose to the internet (for Langdock), run in another terminal:"
echo "  cloudflared tunnel --url http://localhost:$MCP_PROXY_PORT"
echo "  # or: ngrok http $MCP_PROXY_PORT"
echo ""

exec mcp-proxy --port "$MCP_PROXY_PORT" -- env "OBSIDIAN_VAULT_PATH=$OBSIDIAN_VAULT_PATH" obsidian-mcp
