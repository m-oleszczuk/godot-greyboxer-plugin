#!/usr/bin/env bash
set -e

# ==============================================================================
# Greyboxer Plugin Installer for Godot 4
# Usage: ./install.sh /path/to/your/godot/project
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_ADDON="$SCRIPT_DIR/addons/greyboxer"

if [ -z "$1" ]; then
    echo "❌ Error: Missing target Godot project path."
    echo ""
    echo "Usage:"
    echo "  ./install.sh /path/to/your/godot/project"
    echo ""
    echo "Example:"
    echo "  ./install.sh ~/Projects/MyAwesomeGame"
    exit 1
fi

TARGET_PROJECT="$1"

# Resolve absolute path
if [[ "$TARGET_PROJECT" != /* ]]; then
    TARGET_PROJECT="$(cd "$TARGET_PROJECT" 2>/dev/null && pwd || echo "$PWD/$TARGET_PROJECT")"
fi

if [ ! -d "$TARGET_PROJECT" ]; then
    echo "❌ Error: Directory does not exist: $TARGET_PROJECT"
    exit 1
fi

if [ ! -f "$TARGET_PROJECT/project.godot" ]; then
    echo "⚠️  Warning: No 'project.godot' found in $TARGET_PROJECT."
    read -p "Are you sure you want to install here anyway? (y/N): " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 1
    fi
fi

TARGET_ADDONS_DIR="$TARGET_PROJECT/addons"
TARGET_GREYBOXER_DIR="$TARGET_ADDONS_DIR/greyboxer"

echo "📦 Installing Greyboxer into: $TARGET_PROJECT..."

mkdir -p "$TARGET_ADDONS_DIR"

# Copy addon files
rm -rf "$TARGET_GREYBOXER_DIR"
cp -R "$SOURCE_ADDON" "$TARGET_ADDONS_DIR/"

echo "✅ Copied addons/greyboxer successfully!"

# Auto-enable in project.godot if present
PROJECT_FILE="$TARGET_PROJECT/project.godot"
if [ -f "$PROJECT_FILE" ]; then
    if grep -q "res://addons/greyboxer/plugin.cfg" "$PROJECT_FILE"; then
        echo "ℹ️  Greyboxer is already registered in project.godot."
    elif grep -q "\[editor_plugins\]" "$PROJECT_FILE"; then
        # Append to existing [editor_plugins]
        echo "ℹ️  Enabling Greyboxer in existing [editor_plugins] section..."
        # If enabled array exists, insert into it
        if grep -q "enabled=PackedStringArray(" "$PROJECT_FILE"; then
            python3 -c "
import sys
path = '$PROJECT_FILE'
with open(path, 'r') as f:
    content = f.read()
if 'res://addons/greyboxer/plugin.cfg' not in content:
    content = content.replace('enabled=PackedStringArray(', 'enabled=PackedStringArray(\"res://addons/greyboxer/plugin.cfg\", ')
    with open(path, 'w') as f:
        f.write(content)
"
        else
            echo 'enabled=PackedStringArray("res://addons/greyboxer/plugin.cfg")' >> "$PROJECT_FILE"
        fi
        echo "✅ Enabled in project.godot!"
    else
        echo "" >> "$PROJECT_FILE"
        echo "[editor_plugins]" >> "$PROJECT_FILE"
        echo "" >> "$PROJECT_FILE"
        echo 'enabled=PackedStringArray("res://addons/greyboxer/plugin.cfg")' >> "$PROJECT_FILE"
        echo "✅ Created [editor_plugins] and enabled Greyboxer in project.godot!"
    fi
fi

echo ""
echo "🎉 Installation complete!"
echo "👉 Open your project in Godot, select a 3D scene, and look for the 'Greyboxer' dock on the right!"
