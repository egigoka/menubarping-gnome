#!/bin/bash

# MenuBarPing GNOME Extension Uninstall Script
# This script removes the GNOME extension and binary
# Usage: ./uninstall.sh [options]

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
UUID="menubarping@local"
INSTALL_DIR="$HOME/.local/share/gnome-shell/extensions/$UUID"
BIN_DIR="$HOME/.local/bin"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Parse command line arguments
RESTART_SHELL=false
HELP=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --restart)
            RESTART_SHELL=true
            shift
            ;;
        --help|-h)
            HELP=true
            shift
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

if [ "$HELP" = true ]; then
    echo "MenuBarPing GNOME Extension Uninstall Script"
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  --restart      Restart GNOME Shell after uninstall"
    echo "  --help, -h     Show this help message"
    echo ""
    echo "This script will:"
    echo "  1. Disable the extension"
    echo "  2. Remove extension files"
    echo "  3. Remove the binary"
    echo "  4. Remove GSettings schema"
    echo "  5. Note: GNOME Shell restart required"
    echo ""
    exit 0
fi

log_info "MenuBarPing GNOME Extension Uninstall Script"
log_info "=========================================="

# Change to script directory
cd "$SCRIPT_DIR"

# Step 1: Disable the extension
log_info "Disabling the GNOME extension..."

if command -v gnome-extensions &> /dev/null; then
    if gnome-extensions info "$UUID" &> /dev/null; then
        if gnome-extensions disable "$UUID"; then
            log_success "Extension disabled!"
        else
            log_warning "Failed to disable extension"
        fi
    else
        log_info "Extension not found, skipping disable"
    fi
else
    log_warning "gnome-extensions command not available"
fi

# Step 2: Remove extension files
if [ -d "$INSTALL_DIR" ]; then
    log_info "Removing extension files from $INSTALL_DIR..."
    rm -rf "$INSTALL_DIR"
    log_success "Extension files removed!"
else
    log_info "Extension directory not found: $INSTALL_DIR"
fi

# Step 3: Remove the binary
BINARY_PATH="$BIN_DIR/menubarping"
if [ -f "$BINARY_PATH" ]; then
    log_info "Removing binary from $BINARY_PATH..."
    rm -f "$BINARY_PATH"
    log_success "Binary removed!"
else
    log_info "Binary not found: $BINARY_PATH"
fi

# Step 4: Remove GSettings schema
SCHEMA_FILE="$HOME/.local/share/glib-2.0/schemas/org.gnome.shell.extensions.menubarping.gschema.xml"
SCHEMA_COMPILED="$HOME/.local/share/glib-2.0/schemas/gschemas.compiled"

if [ -f "$SCHEMA_FILE" ]; then
    log_info "Removing GSettings schema..."
    rm -f "$SCHEMA_FILE"
    
    # Recompile schemas to remove the extension's schema
    if command -v glib-compile-schemas &> /dev/null; then
        SCHEMA_DIR="$HOME/.local/share/glib-2.0/schemas"
        glib-compile-schemas "$SCHEMA_DIR/"
        log_success "GSettings schema removed and recompiled!"
    else
        log_warning "glib-compile-schemas not available, schema file removed but schemas may need recompilation"
    fi
else
    log_info "GSettings schema not found"
fi

# Step 5: Remove build artifacts
if [ -f "$SCRIPT_DIR/menubarping" ]; then
    log_info "Removing build artifacts..."
    rm -f "$SCRIPT_DIR/menubarping"
    log_success "Build artifacts removed!"
fi

# Step 6: Notify about GNOME Shell restart
log_info "Uninstallation completed successfully!"
echo ""
log_warning "⚠️  GNOME Shell restart recommended"
echo ""
echo "The MenuBarPing extension has been removed but a GNOME Shell restart is recommended:"
echo ""
echo "📱 To apply changes:"
echo "   1. Log out of your GNOME session"
echo "   2. Log back in"
echo ""
echo "📱 Or use the --restart flag to restart automatically:"
echo "   ./uninstall.sh --restart"
echo ""

# Auto-restart if requested
if [ "$RESTART_SHELL" = true ]; then
    echo ""
    log_info "Restarting GNOME Shell automatically..."
    echo ""
    echo "Continuing in 3 seconds..."
    sleep 3
    
    # Try to restart GNOME Shell
    if command -v dbus-send &> /dev/null; then
        dbus-send --print-reply --dest=org.gnome.Shell /org/gnome/Shell org.gnome.Shell.Eval string:'Meta.restart("Restarting…")' 2>/dev/null || {
            log_warning "Could not restart GNOME Shell automatically"
            echo "Please restart manually: log out and back in."
        }
    else
        log_warning "dbus-send not available, please restart manually"
        echo "Please log out and back in."
    fi
fi

# Final summary
echo ""
log_success "Uninstallation completed!"
echo ""
echo "Removed:"
echo "  - Extension files from $INSTALL_DIR"
echo "  - Binary from $BIN_DIR/menubarping"
echo "  - GSettings schema"
echo "  - Build artifacts"
echo ""
log_info "MenuBarPing GNOME Extension has been completely removed!"
