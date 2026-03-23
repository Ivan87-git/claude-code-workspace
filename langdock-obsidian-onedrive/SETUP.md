# Langdock + Obsidian + OneDrive Setup Guide

Connect Langdock to your Obsidian vault using OneDrive as the file transfer layer.

Based on the architecture from [quintsmart.com](https://quintsmart.com/connect-obsidian-langdock), adapted to use OneDrive instead of Google Drive.

## Architecture

```
Langdock (cloud)
 |
 |-- [Binary files] --> OneDrive --> vault/attachments/ --> syncs to local disk
 |
 |-- [Note operations] --> HTTPS (cloudflared) --> mcp-proxy --> obsidian-mcp --> vault filesystem
```

Three bridges:
1. **Langdock Skill** — behavioral layer that routes file uploads vs. note operations
2. **obsidian-mcp + mcp-proxy** — MCP server exposing vault tools over HTTP/SSE
3. **OneDrive sync** — keeps vault in sync between cloud and local disk

**Cloudflare Tunnel** exposes the local MCP server so Langdock can reach it.

## Prerequisites

- Obsidian installed with a vault inside your OneDrive sync folder
- Python 3.11 (not 3.14 — has compatibility issues)
- A Langdock account with MCP server support
- OneDrive integration enabled in Langdock

## Step 1: Install Dependencies

```bash
# Install pipx (if not already installed)
brew install pipx

# Install obsidian-mcp (MUST use Python 3.11)
pipx install obsidian-mcp --python python3.11

# Pin fastmcp to 2.x (3.x has breaking changes)
pipx runpip obsidian-mcp install 'fastmcp>=2.8.1,<3.0.0'

# Apply compatibility patch (fixes ctx.info() errors)
./patch-obsidian-mcp.sh

# Install mcp-proxy
pipx install mcp-proxy

# Install cloudflared
brew install cloudflared
```

## Step 2: Find Your Vault Path

Your Obsidian vault must be inside the OneDrive sync folder:

```bash
# macOS — list OneDrive sync folders
ls ~/Library/CloudStorage/OneDrive*

# Look for your vault (contains a .obsidian/ directory)
ls ~/Library/CloudStorage/OneDrive-Personal/YourVaultName/.obsidian
```

## Step 3: Test Locally

```bash
export OBSIDIAN_VAULT_PATH="$HOME/Library/CloudStorage/OneDrive-Personal/Obsidian/GTD-SecondBrain"
mcp-proxy --port 8080 -- env "OBSIDIAN_VAULT_PATH=$OBSIDIAN_VAULT_PATH" obsidian-mcp
```

Test in another terminal:
```bash
curl -s -X POST http://localhost:8080/mcp \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}'
```

You should see a JSON response with `"serverInfo":{"name":"obsidian-mcp"}`.

## Step 4: Expose via Cloudflare Tunnel

```bash
cloudflared tunnel --url http://localhost:8080
```

This gives you a URL like `https://abc-def-ghi.trycloudflare.com`.

> **Note**: Free tunnel URLs change on restart. For a stable URL, set up a
> [named tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/)
> with your own domain.

## Step 5: Connect Langdock to the MCP Server

1. Go to **Langdock Settings > Integrations > Add Integration**
2. Select **Connect remote MCP**
3. Enter Server URL: `https://your-tunnel-url.trycloudflare.com/sse`
4. Authentication: **None**
5. Click **Create and connect**
6. Langdock should discover 27 tools

## Step 6: Create the Langdock Skill

1. In Langdock, go to **Skills > Add Skill**
2. Choose **Direct Instructions**
3. Use the metadata and instructions from `langdock-skill-obsidian-vault-manager.md`
4. **Attach integrations**: both the MCP connection and OneDrive
5. Save and enable

## Step 7: Verify End-to-End

Test in a Langdock chat:

| Test | What to say | Expected result |
|------|------------|-----------------|
| List folders | "List all folders in my vault" | Returns vault folder structure |
| Create note | "Create a note called 'Test Note' in inbox" | Note appears in vault |
| Search | "Search my vault for notes about [topic]" | Returns matching notes |
| Read | "Show me the content of 'Test Note'" | Returns note content |
| Upload file | "Save this image to my vault" (attach image) | File uploaded via OneDrive |

## Running as a Persistent Service

### MCP Server (launchd)

```bash
cp com.obsidian-mcp-proxy.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.obsidian-mcp-proxy.plist
```

Verify: `launchctl list | grep obsidian`

Stop: `launchctl unload ~/Library/LaunchAgents/com.obsidian-mcp-proxy.plist`

### Cloudflare Tunnel

Run in a separate terminal or as its own launchd service:
```bash
cloudflared tunnel --url http://localhost:8080
```

After restart, update the tunnel URL in Langdock's MCP integration settings.

## Troubleshooting

### `'str' object has no attribute 'info'` error
Run `./patch-obsidian-mcp.sh` and restart the server. This fixes a compatibility
issue between obsidian-mcp and fastmcp 2.8.x.

### MCP server won't start
- Check vault path: `ls "$OBSIDIAN_VAULT_PATH/.obsidian"`
- Check deps: `pipx list | grep -E "obsidian-mcp|mcp-proxy"`
- Check fastmcp version: `pipx runpip obsidian-mcp show fastmcp` (must be 2.x, not 3.x)
- Check logs: `cat /tmp/obsidian-mcp-proxy.stderr.log`

### Langdock says "Failed to update MCP configuration"
- Make sure cloudflared is running and the URL is correct
- Use the `/sse` endpoint in the Langdock URL
- Test the tunnel: `curl https://your-tunnel-url.trycloudflare.com/sse`

### Langdock connects but tools fail
- Check server logs: `cat /tmp/obsidian-mcp-proxy.stderr.log`
- Make sure `./patch-obsidian-mcp.sh` was run
- Restart the MCP server after patching

### Python compatibility
- obsidian-mcp requires Python 3.11: `pipx install obsidian-mcp --python python3.11`
- fastmcp must be 2.x: `pipx runpip obsidian-mcp install 'fastmcp>=2.8.1,<3.0.0'`
- Python 3.14 causes pydantic errors — do not use

## Files in This Directory

| File | Purpose |
|------|---------|
| `start-obsidian-mcp.sh` | Startup script for the MCP server |
| `patch-obsidian-mcp.sh` | Fixes ctx.info() compatibility bug (re-run after upgrades) |
| `com.obsidian-mcp-proxy.plist` | macOS launchd service for auto-start |
| `langdock-skill-obsidian-vault-manager.md` | Langdock skill instructions to paste into Langdock |
| `SETUP.md` | This file |
