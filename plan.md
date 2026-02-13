# Rewrite MenubarPing in GNOME with GTK/Vala

## Context
The existing Python `menubar_ping` app monitors internet connectivity and displays status in the macOS menubar. This GNOME version will provide equivalent functionality for Linux desktop environments using GTK, Vala, and the top bar panel. It will include ICMP ping checks, HTTP checks for Apple/Microsoft connectivity endpoints, IP geolocation via `ipinfo.io`, and desktop notifications.

## Project Location
`/home/user/Developer/gnome/menubarping`

## Architecture

**GNOME Shell Extension** that integrates directly into the top panel, using JavaScript for the shell extension part and Vala for the heavy networking work. The extension appears as a status indicator in the top bar (next to network, battery, etc.).

### Files to Create

```
menubarping/
├── extension.js                   # Main extension entry point
├── metadata.json                   # Extension metadata
├── prefs.js                       # Settings dialog implementation
├── prefs.xml                       # GTK UI definition for settings
├── menubarping.vala               # Core monitoring logic (compiled to gobject)
├── Makefile                       # Build system
├── schemas/
│   └── org.gnome.shell.extensions.menubarping.gschema.xml  # GSettings schema
├── icons/
│   ├── online.svg                 # Green status icon
│   ├── offline.svg                # Red status icon
│   └── partial.svg                # Yellow status icon
└── README.md
```

### Key Components

#### 1. `extension.js` (GNOME Shell Extension)
- Creates `PanelButton` that lives in the top panel bar
- Shows dynamic status: `flag emoji + connectivity + VPN emoji`
  - Connectivity: `✅` when all up, `🟢💔🟢` for mixed status, `…` when loading
  - VPN: `💀` when VPN not active in risk countries, `🥽` when active
- Right-click menu with status details and settings access
- Left-click shows detailed status popup with full info
- Handles extension enable/disable lifecycle
- Communicates with background monitoring service via DBus

#### 2. `menubarping.vala` (Compiled to binary)
- Main monitoring daemon using GLib.MainLoop
- ICMP ping via `Posix.system()` with `/bin/ping -c 1 -W timeout host`
- HTTP checks via Soup.Session:
  - Apple: `http://captive.apple.com/hotspot-detect.html` (verify "Success")
  - Microsoft: `http://www.msftncsi.com/ncsi.txt` (verify "Microsoft NCSI")
- IP geolocation via `https://api.ipify.org` + `https://ipinfo.io/{ip}/json`
- JSON parsing for ipinfo.io responses, cache country for 1 hour
- Concurrent pings using GLib.TaskGroup equivalent
- IPC via DBus for communication with extension
- Configuration management via GSettings
- VPN risk countries: `["ru", "kz", "cn"]`

#### 3. `prefs.js` & `prefs.xml`
- Settings dialog accessible from GNOME Extensions app
- **Status Section**: Country, Public IP, VPN status, per-domain status
- **Settings Section**:
  - Toggle: "Include Apple check" (default: true)
  - Toggle: "Include Microsoft check" (default: true) 
  - Toggle: "Include router" (default: false)
  - Toggle: "VPN safety check" (default: true)
  - Ping interval: segmented picker (1s, 5s, 10s, 30s, 60s)
  - Ignored timeouts: stepper (0-5, default: 1)
  - Custom domains: text field + Add button + removable list
- All settings persist via GSettings

#### 4. GSettings Schema
- Persistent configuration storage with defaults matching Swift version
- Keys:
  - `include-apple-check` (boolean, default: true)
  - `include-microsoft-check` (boolean, default: true)
  - `include-router-check` (boolean, default: false)
  - `include-vpn-check` (boolean, default: true)
  - `ping-interval` (int, default: 10, range: 1-60)
  - `ignored-timeouts` (int, default: 1, range: 0-5)
  - `custom-domains` (array of strings, default: [])

### Network Implementation

#### HTTP Checks (Soup)
```vala
// Apple check
var session = new Soup.Session ();
var message = new Soup.Message ("GET", "http://captive.apple.com/hotspot-detect.html");
// Verify body contains "Success"

// Microsoft check  
var message = new Soup.Message ("GET", "http://www.msftncsi.com/ncsi.txt");
// Verify body is "Microsoft NCSI"
```

#### ICMP Ping
```vala
string cmd = "ping -c 1 -W %d %s".printf(timeout, host);
int exit_code = Posix.system (cmd);
```

#### Geolocation
```vala
// Get public IP
var session = new Soup.Session ();
var message = new Soup.Message ("GET", "https://api.ipify.org");

// Get country from IP
message = new Soup.Message ("GET", "https://ipinfo.io/%s/json".printf(ip));
// Parse JSON response for country code
```

#### Notifications (libnotify)
```vala
// Different urgency levels based on notification type
var notification = new Notify.Notification ("ping_", message, null);
if (is_success) {
    notification.set_urgency (Notify.Urgency.LOW);  // "Purr" equivalent
} else {
    notification.set_urgency (Notify.Urgency.NORMAL);  // "Basso" equivalent
}
notification.show ();
```

### Behavior (matching Swift implementation)
- **Default targets**: Custom domains + `8.8.8.8` + Apple + Microsoft (router optional)
- **Ping timeout**: 20 seconds
- **Interval**: 10 seconds (configurable: 1s, 5s, 10s, 30s, 60s)
- **Ignored timeouts**: 1 before failure notification (configurable 0-5)
- **VPN safety**: Country codes `ru`, `kz`, `cn` show `💀` emoji when VPN not active
- **Notifications** (matching Swift exactly):
  - First run: "Please, wait... Check is running."
  - All online (first): "You are online! All X domains is online."
  - All online (subsequent): "You are back online! All X domains is online."
  - Partial failure: "Just one timeout, worry? X domains of Y is online."
  - Major failure: "Something is wrong! X domains of Y is online."
- **Country caching**: 1 hour cache for geolocation
- **Notification throttling**: Only send when `failedRuns > 1` (avoid spam)
- **Concurrent pings**: All targets pinged simultaneously like Swift TaskGroup

### Build & Installation

#### Makefile targets:
```makefile
all: menubarping

menubarping: menubarping.vala
	valac --pkg gtk4 --pkg libsoup-3.0 --pkg json-glib-1.0 --pkg libnotify menubarping.vala -o menubarping

install: all
	install -d ~/.local/share/gnome-shell/extensions/menubarping@local
	cp extension.js metadata.json prefs.js prefs.xml ~/.local/share/gnome-shell/extensions/menubarping@local/
	install -d ~/.local/share/gnome-shell/extensions/menubarping@local/schemas
	cp schemas/*.gschema.xml ~/.local/share/glib-2.0/schemas/
	glib-compile-schemas ~/.local/share/glib-2.0/schemas/
	install -d ~/.local/share/gnome-shell/extensions/menubarping@local/icons
	cp icons/*.svg ~/.local/share/gnome-shell/extensions/menubarping@local/icons/
	install menubarping ~/.local/bin/

clean:
	rm -f menubarping
```

### Installation Steps
1. `make` - Compile Vala binary
2. `make install` - Install extension to `~/.local/share/gnome-shell/extensions/`
3. Enable via: `gnome-extensions enable menubarping@local`
4. Restart GNOME Shell (Alt+F2, type 'r', press Enter)
5. Status indicator appears in top panel next to system icons

### Verification
1. Install and enable the extension
2. Verify top panel button shows: `flag emoji + connectivity emoji + VPN emoji` (✅ when all up, 🟢💔🟢 for mixed)
3. Left-click for detailed popup, right-click for quick menu
4. Verify status matches Swift version: country, IP, per-domain results
5. Open settings via Extensions app or menu - verify all toggles match Swift defaults
6. Add custom domains, configure ping interval (1s-60s)
7. Test by disconnecting/reconnecting network - verify notifications match Swift
8. Verify VPN emoji `💀` appears for `ru`, `kz`, `cn` without VPN
9. Verify settings persist across shell restarts
10. Verify concurrent ping behavior (all targets checked simultaneously)

### Dependencies
- GNOME Shell 45+
- Vala compiler
- GTK4 development libraries
- libsoup-3.0
- json-glib-1.0  
- libnotify
- glib-compile-schemas

### Distribution
Package for popular distributions:
- Ubuntu/Debian: .deb with dependencies
- Fedora: .rpm spec file
- Arch Linux: PKGBUILD
- Flatpak manifest for sandboxed distribution