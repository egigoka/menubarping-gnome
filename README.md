# MenuBarPing GNOME Extension

A GNOME Shell extension that monitors internet connectivity and displays status in the top panel. This is the Linux/GNOME equivalent of the macOS MenuBarPing application.

## Features

- **Real-time Status**: Shows country flag + connectivity status + VPN status in the top panel
- **Multiple Checks**: ICMP ping, Apple/Microsoft connectivity endpoints, custom domains
- **VPN Safety**: Shows warning emoji when VPN is not active in restricted countries (ru, kz, cn)
- **Smart Notifications**: Throttled notifications for connectivity changes
- **Configurable**: Full settings UI with GNOME Extensions integration
- **Native Integration**: Built with Vala, GTK, and GNOME Shell APIs

## Status Display

The top panel shows: `🏳️ country_flag + connectivity_emoji + vpn_emoji`

- **Connectivity**: 
  - `✅` when all targets are online
  - `🟢💔🟢` for mixed status (shows each target)
  - `…` while loading
- **VPN** (when enabled):
  - `🥽` when VPN is active or not in risk country
  - `💀` when VPN is not active in restricted countries

## Requirements

- GNOME Shell 45+
- **valac** - Vala compiler
- **gtk4-dev** - GTK4 development libraries  
- **libsoup-3.0-dev** - HTTP client library
- **json-glib-1.0-dev** - JSON parsing library
- **libnotify-dev** - Desktop notifications
- **gnome-shell-extension-prefs** - GNOME Extensions CLI

### Ubuntu/Debian Installation

```bash
sudo apt install valac libgtk-4-dev libsoup-3.0-dev libjson-glib-dev libnotify-dev gnome-shell-extension-prefs
```

### Fedora Installation

```bash
sudo dnf install vala gtk4-devel libsoup3-devel json-glib-devel libnotify-devel gnome-shell-extensions
```

### Arch Linux Installation

```bash
sudo pacman -S vala gtk4 libsoup json-glib libnotify gnome-shell-extensions
```

### NixOS Installation

**For system-wide installation** (add to `configuration.nix`):

```nix
environment.systemPackages = with pkgs; [
  vala
  gtk4
  libsoup
  json-glib
  libnotify
  gnome.gnome-shell
  gnome.gnome-shell-extensions
];
```

**For home-manager** (add to `home.nix`):

```nix
home.packages = with pkgs; [
  vala
  gtk4
  libsoup
  json-glib
  libnotify
  gnome.gnome-shell
  gnome.gnome-shell-extensions
];
```

**For temporary development environment**:

```bash
nix-shell -p vala gtk4 libsoup json-glib libnotify gnome.gnome-shell gnome.gnome-shell-extensions
```

**For building only**:

```bash
nix-shell -p vala gtk4 libsoup json-glib libnotify
```

## Installation

1. **Clone or download this extension**
   ```bash
   cd /path/to/gnome/menubarping
   ```

2. **Build and install**
   ```bash
   ./build_and_install.sh
   ```

3. **Restart GNOME Shell** (required)
   - Press `Alt+F2`
   - Type `r` and press Enter
   - Or use: `./build_and_install.sh --restart`

   Note: The script will provide detailed restart instructions and notify you when a restart is needed

## Usage

### Basic Usage

- **Status Display**: The extension appears in the top panel showing your current connectivity status
- **Left Click**: Shows detailed popup with country, IP, VPN status, and per-domain results
- **Right Click**: Quick menu with settings access and quit option

### Configuration

Access settings through:

1. **GNOME Extensions app**: Find "MenuBarPing" and click the gear icon
2. **Right-click menu**: Right-click the panel indicator and select "Settings"
3. **Command line**: `gnome-extensions prefs menubarping@local`

#### Settings Options

- **Apple Check**: Enable/disable Apple captive portal check
- **Microsoft Check**: Enable/disable Microsoft NCSI check  
- **Router Check**: Ping default gateway (192.168.1.1)
- **VPN Safety Check**: Show VPN status warnings
- **Ping Interval**: How often to check (1s, 5s, 10s, 30s, 60s)
- **Ignored Timeouts**: How many failures to ignore before notification (0-5)
- **Custom Domains**: Add/remove additional hostnames to ping

### Default Configuration

- **Targets**: 8.8.8.8 + Apple check + Microsoft check
- **Interval**: 10 seconds
- **Ignored Timeouts**: 1
- **VPN Safety**: Enabled
- **Router Check**: Disabled

## Development

### Build Commands

```bash
# Build and install (recommended)
./build_and_install.sh

# Build and install with auto-restart
./build_and_install.sh --restart

# Skip dependency checking
./build_and_install.sh --skip-deps

# Uninstall
./uninstall.sh

# Uninstall with auto-restart
./uninstall.sh --restart

# Show help
./build_and_install.sh --help
./uninstall.sh --help
```

### Project Structure

```
menubarping/
├── extension.js                       # GNOME Shell extension entry point
├── metadata.json                       # Extension metadata
├── prefs.js                           # Settings dialog implementation  
├── prefs.xml                          # GTK UI definition for settings
├── menubarping.vala                   # Core monitoring logic (Vala)
├── Makefile                           # Build system
├── schemas/                           # GSettings schema
│   └── org.gnome.shell.extensions.menubarping.gschema.xml
├── icons/                             # Status icons
│   ├── online.svg
│   ├── offline.svg
│   └── partial.svg
└── README.md
```

### Architecture

- **extension.js**: GNOME Shell PanelButton with status display and menu
- **menubarping.vala**: Background daemon handling network checks via IPC
- **prefs.js/prefs.xml**: GTK4 settings interface
- **GSettings**: Persistent configuration storage

## Troubleshooting

### Extension Not Appearing

1. Check if extension is enabled:
   ```bash
   gnome-extensions list --enabled | grep menubarping
   ```

2. Enable manually:
   ```bash
   gnome-extensions enable menubarping@local
   ```

3. Restart GNOME Shell:
   - `Alt+F2`, type `r`, press Enter
   - Or: `make restart-shell`

### Build Errors

1. Check dependencies:
   ```bash
   ./build_and_install.sh --skip-deps
   ```

2. Install missing dependencies (see Requirements section)
   
3. To skip dependency checking temporarily:
   ```bash
   ./build_and_install.sh --skip-deps
   ```

### Binary Not Found

If the menubarping binary isn't found:

1. Verify installation:
   ```bash
   ls -la ~/.local/bin/menubarping
   ```

2. Add ~/.local/bin to PATH if needed:
   ```bash
   echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
   source ~/.bashrc
   ```

### Debug Mode

Enable debug logging:

1. Set debug environment variable:
   ```bash
   export MENUBARPING_DEBUG=1
   ```

2. Check logs:
   ```bash
   journalctl -f | grep menubarping
   ```

### Build Troubleshooting

If you encounter dependency issues, you can skip the dependency check:

```bash
./build_and_install.sh --skip-deps
```

But make sure to install the required packages first:

**Ubuntu/Debian:**
```bash
sudo apt install valac libgtk-4-dev libsoup-3.0-dev libjson-glib-dev libnotify-dev gnome-shell-extension-prefs
```

**Fedora:**
```bash
sudo dnf install vala gtk4-devel libsoup3-devel json-glib-devel libnotify-devel gnome-shell-extensions
```

**Arch Linux:**
```bash
sudo pacman -S vala gtk4 libsoup json-glib libnotify gnome-shell-extensions
```

**NixOS:**
```bash
# Temporary development environment
nix-shell -p vala gtk4 libsoup json-glib libnotify gnome.gnome-shell gnome.gnome-shell-extensions

# Or add to system configuration
# See "NixOS Installation" section above
```

## Uninstallation

```bash
./uninstall.sh
```

The script will remove all files and recommend a GNOME Shell restart. To auto-restart:

```bash
./uninstall.sh --restart
```

## License

This project follows the same license as the original MenuBarPing application.

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly with `make check-deps` and `make dev-install`
5. Submit a pull request

## Related Projects

- [MenuBarPing for macOS](https://github.com/egigoka/menubarping) - Original Swift/SwiftUI version
- [MenuBarPing for Python](https://github.com/egigoka/menubarping-python) - Original Python version with rumps