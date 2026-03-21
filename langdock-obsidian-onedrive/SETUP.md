# Langdock + Obsidian + OneDrive Setup Guide

Connect Langdock to your Obsidian vault using OneDrive as the file transfer layer.

Based on the architecture from [quintsmart.com](https://quintsmart.com/connect-obsidian-langdock), adapted to use OneDrive instead of Google Drive.

## Architecture

```
Langdock (cloud)
 |
 |-- [Binary files] --> OneDrive --> vault/attachments/ --> syncs to local disk
 |
 |-- [Note operations] --> SSE/HTTP --> mcp-proxy --> obsidian-mcp --> vault filesystem
```

Three bridges:
1. **Langdock Skill** — behavioral layer that routes file uploads vs. note operations
2. **obsidian-mcp + mcp-proxy** — MCP server exposing vault tools over HTTP/SSE
3. **OneDrive sync** — keeps vault in sync between cloud and local disk

## Prerequisites

- Obsidian installed with a vault inside your OneDrive sync folder
- Python 3.10+
- A Langdock account with MCP server support
- OneDrive integration enabled in Langdock

## Step 1: Install Dependencies

```bash
# Install obsidian-mcp (the MCP server for Obsidian vaults)
pip install obsidian-mcp

# Install mcp-proxy (bridges stdio to HTTP/SSE for Langdock)
pip install mcp-proxy
```

Alternative using pipx (isolated environments):
```bash
pipx install obsidian-mcp
pipx install mcp-proxy
```

## Step 2: Find Your Vault Path

Your Obsidian vault must be inside the OneDrive sync folder. Find it:

```bash
# macOS — list OneDrive sync folders
ls ~/Library/CloudStorage/OneDrive*

# Look for your vault (contains a .obsidian/ directory)
ls ~/Library/CloudStorage/OneDrive-Personal/YourVaultName/.obsidian
```

Typical paths:
- **macOS**: `~/Library/CloudStorage/OneDrive-Personal/ObsidianVault`
- **Windows**: `C:\Users\<you>\OneDrive\ObsidianVault`

## Step 3: Test Locally

```bash
# Set your vault path and run
export OBSIDIAN_VAULT_PATH="$HOME/Library/CloudStorage/OneDrive-Personal/ObsidianVault"
obsidian-mcp
```

This runs in stdio mode. Press Ctrl+C to stop. If it starts without errors, the package works.

## Step 4: Start the MCP Server with HTTP/SSE

Use the provided startup script:

```bash
# Edit the script to set your vault path, then:
./start-obsidian-mcp.sh
```

Or run directly:

```bash
export OBSIDIAN_VAULT_PATH="$HOME/Library/CloudStorage/OneDrive-Personal/ObsidianVault"
mcp-proxy --port 8080 -- obsidian-mcp
```

The SSE endpoint is now available at `http://localhost:8080/sse`.

## Step 5: Expose to the Internet

Langdock is a cloud service, so it needs to reach your local MCP server. Use a tunnel:

### Option A: Cloudflare Tunnel (recommended, free)

```bash
# Install cloudflared
brew install cloudflared

# Start the tunnel
cloudflared tunnel --url http://localhost:8080
```

This gives you a URL like `https://abc123.trycloudflare.com`. Your SSE endpoint becomes `https://abc123.trycloudflare.com/sse`.

### Option B: ngrok

```bash
brew install ngrok
ngrok http 8080
```

### Option C: Tailscale Funnel

```bash
tailscale funnel 8080
```

> **Note**: Free Cloudflare Tunnel URLs change on restart. For a stable URL, set up a [named tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) with your own domain.

## Step 6: Connect Langdock to the MCP Server

1. Go to **Langdock Settings > Integrations**
2. Add a new **MCP connection**
3. Enter the SSE URL from your tunnel: `https://your-tunnel-url/sse`
4. Test the connection — Langdock should discover tools like `read_note`, `create_note`, `search_notes`, etc.
5. Enable all discovered tools
6. Save

## Step 7: Set Up the Obsidian Attachments Folder

1. In your Obsidian vault, create an `attachments/` folder if it doesn't exist
2. In Obsidian: **Settings > Files & Links > Default location for new attachments**
3. Set to "In the folder specified below" and enter `attachments`

## Step 8: Create the Langdock Skill

1. In Langdock, go to **Skills > Add Skill**
2. Choose **Direct Instructions**
3. Use the metadata and instructions from `langdock-skill-obsidian-vault-manager.md`
4. **Attach integrations**: both the MCP connection and OneDrive
5. Save and enable

## Step 9: Verify End-to-End

Test these in a Langdock chat:

| Test | What to say | Expected result |
|------|------------|-----------------|
| Create note | "Create a note called 'Test Note' in inbox with some test content" | MCP `create_note` is called, note appears in vault |
| Search | "Search my vault for notes about [topic]" | MCP `search_notes` returns results |
| Read | "Show me the content of 'Test Note'" | MCP `read_note` returns content |
| Upload file | "Save this image to my vault" (attach image) | File uploaded to OneDrive vault/attachments/, syncs locally |
| Upload + note | "Save this PDF and create a note linking to it" | PDF via OneDrive, note via MCP with `![[attachments/file.pdf]]` |

## Step 10: Run as a Persistent Service (Optional)

To keep the MCP server running across reboots on macOS:

1. Edit `com.obsidian-mcp-proxy.plist`:
   - Update `OBSIDIAN_VAULT_PATH` with your actual vault path
   - Update `YOURUSERNAME` with your macOS username
   - Verify the paths to `mcp-proxy` and `obsidian-mcp` binaries (`which mcp-proxy`)

2. Install the service:
   ```bash
   cp com.obsidian-mcp-proxy.plist ~/Library/LaunchAgents/
   launchctl load ~/Library/LaunchAgents/com.obsidian-mcp-proxy.plist
   ```

3. Check it's running:
   ```bash
   launchctl list | grep obsidian
   curl http://localhost:8080/sse
   ```

4. To stop:
   ```bash
   launchctl unload ~/Library/LaunchAgents/com.obsidian-mcp-proxy.plist
   ```

> Don't forget to also run your tunnel (cloudflared) as a persistent service if you want Langdock access across reboots.

## Troubleshooting

### MCP server won't start
- Check vault path exists: `ls "$OBSIDIAN_VAULT_PATH/.obsidian"`
- Check dependencies: `pip list | grep -E "obsidian-mcp|mcp-proxy"`
- Check logs: `cat /tmp/obsidian-mcp-proxy.stderr.log`

### Langdock can't connect
- Verify tunnel is running and URL is correct
- Test locally first: `curl http://localhost:8080/sse`
- Check firewall isn't blocking the port

### Files uploaded via OneDrive don't appear in vault
- OneDrive sync can take a few seconds to minutes
- Check OneDrive sync status in the system tray/menu bar
- Verify the upload went to the correct folder path in OneDrive

### Tools not showing in Langdock
- Re-test the MCP connection in Langdock settings
- Check that the SSE URL ends with `/sse`
- Restart the MCP server and tunnel
