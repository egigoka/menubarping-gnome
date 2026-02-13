#!/bin/bash

# MenuBarPing GNOME Extension Build and Install Script
# This script builds the Vala binary and installs the GNOME extension
# Usage: ./build_and_install.sh [options]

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
SCHEMA_DIR="$HOME/.local/share/glib-2.0/schemas"
BIN_DIR="$HOME/.local/bin"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALA_FLAGS="--pkg gtk4 --pkg libsoup-3.0 --pkg json-glib-1.0 --pkg libnotify --pkg posix"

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
SKIP_DEPS_CHECK=false
HELP=false
ORIGINAL_ARGS=("$@")

while [[ $# -gt 0 ]]; do
    case $1 in
        --restart)
            RESTART_SHELL=true
            shift
            ;;
        --skip-deps)
            SKIP_DEPS_CHECK=true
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
    echo "MenuBarPing GNOME Extension Build and Install Script"
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  --restart      Restart GNOME Shell after installation"
    echo "  --skip-deps    Skip dependency checking"
    echo "  --help, -h     Show this help message"
    echo ""
    echo "This script will:"
    echo "  1. Check dependencies"
    echo "  2. Build the Vala binary"
    echo "  3. Install the GNOME extension"
    echo "  4. Install and compile GSettings schema"
    echo "  5. Install the binary to ~/.local/bin"
    echo "  6. Enable the extension"
    echo "  7. Note: GNOME Shell restart required"
    echo ""
    exit 0
fi

log_info "MenuBarPing GNOME Extension Build and Install Script"
log_info "=================================================="

# Change to script directory
cd "$SCRIPT_DIR"

# Detect NixOS once and, when needed, bootstrap a nix-shell with build dependencies.
IS_NIXOS=false
if [ -f "/etc/nixos-release" ] || grep -q '^ID=nixos$' /etc/os-release 2>/dev/null; then
    IS_NIXOS=true
fi

if [ "$IS_NIXOS" = true ] && [ -z "$IN_NIX_SHELL" ] && [ -z "$MENUBARPING_NIX_REEXEC" ]; then
    if command -v nix-shell &> /dev/null; then
        log_info "NixOS detected outside a Nix dev shell; re-running with nix-shell dependencies..."
        ARGS_ESCAPED=""
        for arg in "${ORIGINAL_ARGS[@]}"; do
            ARGS_ESCAPED+=" $(printf '%q' "$arg")"
        done
        if nix-shell -p vala pkg-config gtk4 libsoup_3 json-glib libnotify \
            --run "MENUBARPING_NIX_REEXEC=1 bash \"$SCRIPT_DIR/build_and_install.sh\"$ARGS_ESCAPED"; then
            exit 0
        fi

        log_warning "nix-shell with libsoup_3 failed, retrying with libsoup..."
        if nix-shell -p vala pkg-config gtk4 libsoup json-glib libnotify \
            --run "MENUBARPING_NIX_REEXEC=1 bash \"$SCRIPT_DIR/build_and_install.sh\"$ARGS_ESCAPED"; then
            exit 0
        fi
    fi

    if command -v nix &> /dev/null; then
        log_info "NixOS detected outside a Nix dev shell; re-running with nix shell dependencies..."
        if env MENUBARPING_NIX_REEXEC=1 \
            nix shell \
            nixpkgs#vala nixpkgs#pkg-config nixpkgs#gtk4 nixpkgs#libsoup_3 nixpkgs#json-glib nixpkgs#libnotify \
            --command bash "$SCRIPT_DIR/build_and_install.sh" "${ORIGINAL_ARGS[@]}"; then
            exit 0
        fi

        log_warning "nix shell with libsoup_3 failed, retrying with libsoup..."
        exec env MENUBARPING_NIX_REEXEC=1 \
            nix shell \
            nixpkgs#vala nixpkgs#pkg-config nixpkgs#gtk4 nixpkgs#libsoup nixpkgs#json-glib nixpkgs#libnotify \
            --command bash "$SCRIPT_DIR/build_and_install.sh" "${ORIGINAL_ARGS[@]}"
    fi

    log_warning "NixOS detected but neither nix shell nor nix-shell is available; dependency checks may fail."
fi

check_standard_deps() {
    missing_system=()
    missing_dev=()
    found_deps=()
    
    # Check valac (Vala compiler)
    log_info "🔍 Checking for valac (Vala compiler)..."
    if ! command -v valac &> /dev/null; then
        missing_system+=("valac")
        log_error "   ❌ valac not found in PATH"
    else
        valac_version=$(valac --version 2>/dev/null || echo "version unknown")
        found_deps+=("valac ($valac_version)")
        log_success "   ✅ valac found: $valac_version"
    fi
    
    # Check pkg-config packages
    log_info "🔍 Checking development libraries via pkg-config..."
    
    # GTK4
    if ! pkg-config --exists gtk4; then
        missing_dev+=("gtk4-dev")
        log_error "   ❌ gtk4 development libraries not found"
    else
        gtk4_version=$(pkg-config --modversion gtk4 2>/dev/null || echo "version unknown")
        gtk4_prefix=$(pkg-config --variable=prefix gtk4 2>/dev/null || echo "unknown")
        found_deps+=("gtk4-dev ($gtk4_version at $gtk4_prefix)")
        log_success "   ✅ gtk4-dev found: $gtk4_version"
    fi
    
    # libsoup-3.0
    if ! pkg-config --exists libsoup-3.0; then
        missing_dev+=("libsoup-3.0-dev")
        log_error "   ❌ libsoup-3.0 development libraries not found"
    else
        soup_version=$(pkg-config --modversion libsoup-3.0 2>/dev/null || echo "version unknown")
        found_deps+=("libsoup-3.0-dev ($soup_version)")
        log_success "   ✅ libsoup-3.0-dev found: $soup_version"
    fi
    
    # json-glib-1.0
    if ! pkg-config --exists json-glib-1.0; then
        missing_dev+=("json-glib-1.0-dev")
        log_error "   ❌ json-glib-1.0 development libraries not found"
    else
        json_version=$(pkg-config --modversion json-glib-1.0 2>/dev/null || echo "version unknown")
        found_deps+=("json-glib-1.0-dev ($json_version)")
        log_success "   ✅ json-glib-1.0-dev found: $json_version"
    fi
    
    # libnotify
    if ! pkg-config --exists libnotify; then
        missing_dev+=("libnotify-dev")
        log_error "   ❌ libnotify development libraries not found"
    else
        notify_version=$(pkg-config --modversion libnotify 2>/dev/null || echo "version unknown")
        found_deps+=("libnotify-dev ($notify_version)")
        log_success "   ✅ libnotify-dev found: $notify_version"
    fi
    
    # Check gnome-extensions CLI
    log_info "🔍 Checking for gnome-extensions CLI..."
    if ! command -v gnome-extensions &> /dev/null; then
        missing_system+=("gnome-extensions-cli")
        log_error "   ❌ gnome-extensions command not found"
    else
        gnome_ext_path=$(which gnome-extensions 2>/dev/null || echo "unknown")
        found_deps+=("gnome-extensions-cli ($gnome_ext_path)")
        log_success "   ✅ gnome-extensions found: $gnome_ext_path"
    fi
}

check_nixos_deps() {
    if [ -z "$IN_NIX_SHELL" ] && [ -z "$MENUBARPING_NIX_REEXEC" ]; then
        log_warning "Not running inside nix-shell/nix develop; PATH-based dependency checks may fail on NixOS."
        log_info "Tip: nix-shell -p vala pkg-config gtk4 libsoup_3 json-glib libnotify"
    fi

    check_standard_deps
}

# Step 1: Check dependencies
if [ "$SKIP_DEPS_CHECK" = false ]; then
    if [ "$IS_NIXOS" = true ]; then
        log_info "NixOS detected, using special dependency checking..."
        check_nixos_deps
    else
        log_info "Checking dependencies..."
        check_standard_deps
    fi

    if [ ${#missing_system[@]} -gt 0 ] || [ ${#missing_dev[@]} -gt 0 ]; then
        echo ""
        log_error "Missing required dependencies."
        if [ ${#missing_system[@]} -gt 0 ]; then
            echo "Missing system tools: ${missing_system[*]}"
        fi
        if [ ${#missing_dev[@]} -gt 0 ]; then
            echo "Missing development libraries: ${missing_dev[*]}"
        fi
        echo ""
        log_info "Install dependencies, then re-run this script."
        exit 1
    fi
fi

# Step 2: Build Vala binary
log_info "Building Vala binary..."
valac $VALA_FLAGS menubarping.vala -o menubarping
log_success "Binary built: $SCRIPT_DIR/menubarping"

# Step 3: Install GNOME extension files
log_info "Installing extension files..."
mkdir -p "$INSTALL_DIR"
cp extension.js metadata.json prefs.js prefs.xml "$INSTALL_DIR/"
if [ -d "icons" ]; then
    cp -r icons "$INSTALL_DIR/"
fi
log_success "Extension files installed to $INSTALL_DIR"

# Step 4: Install and compile GSettings schema
log_info "Installing GSettings schema..."
mkdir -p "$SCHEMA_DIR"
cp schemas/*.gschema.xml "$SCHEMA_DIR/"
if command -v glib-compile-schemas &> /dev/null; then
    glib-compile-schemas "$SCHEMA_DIR/"
    log_success "Schema installed and compiled"
else
    log_warning "glib-compile-schemas not found; schema copied but not compiled"
fi

# Step 5: Install binary
log_info "Installing binary..."
mkdir -p "$BIN_DIR"
install -m 755 menubarping "$BIN_DIR/menubarping"
log_success "Binary installed to $BIN_DIR/menubarping"

# Step 6: Enable extension
log_info "Enabling extension..."
if command -v gnome-extensions &> /dev/null; then
    if gnome-extensions enable "$UUID"; then
        log_success "Extension enabled: $UUID"
    else
        log_warning "Could not enable extension automatically. You can enable it manually:"
        echo "  gnome-extensions enable $UUID"
    fi
else
    log_warning "gnome-extensions command not available. Enable manually when available."
fi

# Step 7: Restart guidance / optional restart
echo ""
log_warning "GNOME Shell restart required to fully load changes"
echo "Restart manually: log out of your GNOME session and log back in."

if [ "$RESTART_SHELL" = true ]; then
    echo ""
    log_info "Attempting GNOME Shell restart..."
    if command -v dbus-send &> /dev/null; then
        dbus-send --print-reply --dest=org.gnome.Shell /org/gnome/Shell org.gnome.Shell.Eval string:'Meta.restart("Restarting…")' 2>/dev/null || {
            log_warning "Automatic restart failed. Restart manually by logging out and back in."
        }
    else
        log_warning "dbus-send not available. Restart manually by logging out and back in."
    fi
fi

echo ""
log_success "Installation completed!"
