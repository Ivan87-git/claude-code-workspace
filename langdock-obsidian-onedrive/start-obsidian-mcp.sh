#!/usr/bin/env bash
# start-obsidian-mcp.sh
# Starts obsidian-mcp behind mcp-proxy so Langdock can reach it via SSE/HTTP.
#
# Usage:
#   ./start-obsidian-mcp.sh
#
# Prerequisites:
#   pipx install obsidian-mcp --python python3.11
#   pipx runpip obsidian-mcp install 'fastmcp>=2.8.1,<3.0.0'
#   ./patch-obsidian-mcp.sh
#   pipx install mcp-proxy
#   brew install cloudflared
#
# Environment variables (set below or export before running):
#   OBSIDIAN_VAULT_PATH  — absolute path to your Obsidian vault inside OneDrive
#   MCP_PROXY_PORT       — port for the SSE/HTTP endpoint (default: 8080)

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────
export OBSIDIAN_VAULT_PATH="${OBSIDIAN_VAULT_PATH:-$HOME/Library/CloudStorage/OneDrive-Personal/Obsidian/GTD-SecondBrain}"

MCP_PROXY_PORT="${MCP_PROXY_PORT:-8080}"

# ── Preflight checks ────────────────────────────────────────────────
if [ ! -d "$OBSIDIAN_VAULT_PATH" ]; then
  echo "ERROR: Vault not found at $OBSIDIAN_VAULT_PATH"
  echo "Set OBSIDIAN_VAULT_PATH to your Obsidian vault inside OneDrive."
  exit 1
fi

if ! command -v mcp-proxy &>/dev/null; then
  echo "ERROR: mcp-proxy not found. Install with: pipx install mcp-proxy"
  exit 1
fi

if ! command -v obsidian-mcp &>/dev/null; then
  echo "ERROR: obsidian-mcp not found. Install with: pipx install obsidian-mcp --python python3.11"
  exit 1
fi

# ── Start ────────────────────────────────────────────────────────────
echo "Starting obsidian-mcp server..."
echo "  Vault:  $OBSIDIAN_VAULT_PATH"
echo "  Port:   $MCP_PROXY_PORT"
echo "  SSE:    http://localhost:$MCP_PROXY_PORT/sse"
echo "  MCP:    http://localhost:$MCP_PROXY_PORT/mcp"
echo ""
echo "To expose to the internet (for Langdock), run in another terminal:"
echo "  cloudflared tunnel --url http://localhost:$MCP_PROXY_PORT"
echo ""
echo "Then use the cloudflared URL + /sse in Langdock, e.g.:"
echo "  https://abc123.trycloudflare.com/sse"
echo ""

exec mcp-proxy --port "$MCP_PROXY_PORT" -- env "OBSIDIAN_VAULT_PATH=$OBSIDIAN_VAULT_PATH" obsidian-mcp
