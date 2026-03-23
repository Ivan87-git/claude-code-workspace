#!/usr/bin/env bash
# patch-obsidian-mcp.sh
# Patches obsidian-mcp to fix ctx.info() compatibility with fastmcp 2.8.x
#
# The obsidian-mcp package uses ctx.info() for logging inside tool functions,
# but fastmcp 2.8.x sometimes passes ctx as a string instead of a Context
# object, causing "'str' object has no attribute 'info'" errors.
#
# This patch adds a safe wrapper that falls back to Python logging when
# ctx is not a proper Context object.
#
# Re-run this script after reinstalling or upgrading obsidian-mcp.

set -euo pipefail

# Find the obsidian-mcp site-packages directory
SITE_PACKAGES=$(python3 -c "
import importlib.util, os
spec = importlib.util.find_spec('obsidian_mcp')
if spec and spec.origin:
    print(os.path.dirname(spec.origin))
" 2>/dev/null || true)

# If not found via python3, try the pipx venv directly
if [ -z "$SITE_PACKAGES" ] || [ ! -d "$SITE_PACKAGES" ]; then
  for pyver in 3.11 3.12 3.13; do
    candidate="$HOME/.local/pipx/venvs/obsidian-mcp/lib/python$pyver/site-packages/obsidian_mcp"
    if [ -d "$candidate" ]; then
      SITE_PACKAGES="$candidate"
      break
    fi
  done
fi

if [ -z "$SITE_PACKAGES" ] || [ ! -d "$SITE_PACKAGES" ]; then
  echo "ERROR: Could not find obsidian_mcp package. Is it installed?"
  echo "Install with: pipx install obsidian-mcp --python python3.11"
  exit 1
fi

echo "Patching obsidian-mcp at: $SITE_PACKAGES"

# ── Step 1: Create ctx_patch.py ──────────────────────────────────────
cat > "$SITE_PACKAGES/ctx_patch.py" << 'PYEOF'
"""
Patch for obsidian-mcp ctx.info() compatibility with fastmcp 2.8.x.

When ctx is passed as a string (or None) instead of a Context object,
the ctx.info/warning/error calls crash. This module provides a safe
wrapper that turns ctx into a no-op logger when it's not a proper Context.
"""
import logging

logger = logging.getLogger("obsidian_mcp.ctx_patch")


class SafeCtx:
    """A no-op context that silently ignores .info/.warning/.error calls."""

    def info(self, msg):
        logger.debug(msg)

    def warning(self, msg):
        logger.warning(msg)

    def error(self, msg):
        logger.error(msg)

    def debug(self, msg):
        logger.debug(msg)


_safe = SafeCtx()


def ensure_ctx(ctx):
    """Return ctx if it has .info(), otherwise return a safe fallback."""
    if ctx is not None and hasattr(ctx, "info"):
        return ctx
    return _safe
PYEOF
echo "  Created ctx_patch.py"

# ── Step 2: Patch all tool files ─────────────────────────────────────
TOOLS_DIR="$SITE_PACKAGES/tools"
FILES_TO_PATCH=(
  "search_discovery.py"
  "organization.py"
  "note_management.py"
  "image_management.py"
  "view_note_images.py"
)

for filename in "${FILES_TO_PATCH[@]}"; do
  filepath="$TOOLS_DIR/$filename"
  if [ ! -f "$filepath" ]; then
    echo "  Skipping $filename (not found)"
    continue
  fi

  python3 << PYEOF
import re

filepath = "$filepath"
with open(filepath, "r") as f:
    content = f.read()

if "ensure_ctx" in content:
    print(f"  Already patched: $filename")
else:
    # Add import
    content = "from obsidian_mcp.ctx_patch import ensure_ctx\n" + content

    # Find all async functions with ctx parameter and add ensure_ctx after docstring
    functions_with_ctx = re.findall(
        r'(async def \w+\([^)]*ctx[^)]*\):.*?""".*?""")',
        content, re.DOTALL
    )
    for func in functions_with_ctx:
        if "ensure_ctx" not in func:
            patched = func + "\n    ctx = ensure_ctx(ctx)"
            content = content.replace(func, patched)

    with open(filepath, "w") as f:
        f.write(content)
    print(f"  Patched: $filename")
PYEOF
done

echo ""
echo "Done! Restart the MCP server for changes to take effect."
