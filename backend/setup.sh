#!/bin/bash
set -e

VENV_DIR="${1:-$HOME/Library/Application Support/OmniVoiceMac/venv}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "=== OmniVoice Backend Setup ==="
echo "Venv directory: $VENV_DIR"

# Check Python version — search common locations including Homebrew
PYTHON=""
SEARCH_PATHS=(
    /opt/homebrew/bin/python3.13
    /opt/homebrew/bin/python3.12
    /opt/homebrew/bin/python3.11
    /opt/homebrew/bin/python3.10
    /usr/local/bin/python3.13
    /usr/local/bin/python3.12
    /usr/local/bin/python3.11
    /usr/local/bin/python3.10
)

# First check explicit paths, then fall back to PATH
for cmd in "${SEARCH_PATHS[@]}" python3.13 python3.12 python3.11 python3.10 python3; do
    if [ -x "$cmd" ] || command -v "$cmd" &>/dev/null; then
        RESOLVED="$cmd"
        [ ! -x "$cmd" ] && RESOLVED="$(command -v "$cmd")"
        ver=$("$RESOLVED" -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>/dev/null) || continue
        major=$(echo "$ver" | cut -d. -f1)
        minor=$(echo "$ver" | cut -d. -f2)
        if [ "$major" -ge 3 ] && [ "$minor" -ge 10 ]; then
            PYTHON="$RESOLVED"
            echo "Found Python $ver at $RESOLVED"
            break
        fi
    fi
done

if [ -z "$PYTHON" ]; then
    echo "ERROR: Python 3.10+ not found. Please install Python 3.10 or later."
    exit 1
fi

# Create venv if it doesn't exist
if [ ! -d "$VENV_DIR" ]; then
    echo "Creating virtual environment..."
    "$PYTHON" -m venv "$VENV_DIR"
fi

# Activate and install
echo "Installing dependencies..."
source "$VENV_DIR/bin/activate"
pip install --upgrade pip
pip install -r "$SCRIPT_DIR/requirements.txt"

echo ""
echo "=== Setup complete! ==="
echo "To start the server:"
echo "  source \"$VENV_DIR/bin/activate\""
echo "  python \"$SCRIPT_DIR/server.py\""
