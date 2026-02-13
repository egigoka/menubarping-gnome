# Makefile for MenuBarPing GNOME Extension

# Configuration
UUID = menubarping@local
INSTALL_DIR = $(HOME)/.local/share/gnome-shell/extensions/$(UUID)
SCHEMA_DIR = $(HOME)/.local/share/glib-2.0/schemas
BIN_DIR = $(HOME)/.local/bin
VALA_FLAGS = --pkg gtk4 --pkg libsoup-3.0 --pkg json-glib-1.0 --pkg libnotify --pkg posix

# Default target
.PHONY: all
all: menubarping

# Build Vala binary
menubarping: menubarping.vala
	valac $(VALA_FLAGS) menubarping.vala -o menubarping

# Install extension and binary
.PHONY: install
install: all
	# Create installation directory
	install -d $(INSTALL_DIR)
	
	# Copy extension files
	cp extension.js metadata.json prefs.js prefs.xml $(INSTALL_DIR)/
	
	# Copy icons if they exist
	if [ -d "icons" ]; then \
		cp -r icons $(INSTALL_DIR)/; \
	fi
	
	# Install and compile GSettings schema
	install -d $(SCHEMA_DIR)
	cp schemas/*.gschema.xml $(SCHEMA_DIR)/
	glib-compile-schemas $(SCHEMA_DIR)/
	
	# Install binary
	install -d $(BIN_DIR)
	install menubarping $(BIN_DIR)/
	
	@echo "Installation complete!"
	@echo "Enable the extension with: gnome-extensions enable $(UUID)"
	@echo "Or restart GNOME Shell with: Alt+F2, type 'r', press Enter"

# Uninstall extension
.PHONY: uninstall
uninstall:
	rm -rf $(INSTALL_DIR)
	rm -f $(BIN_DIR)/menubarping
	@echo "Extension uninstalled"

# Clean build artifacts
.PHONY: clean
clean:
	rm -f menubarping
	@echo "Cleaned build artifacts"

# Enable extension (requires GNOME Shell)
.PHONY: enable
enable:
	gnome-extensions enable $(UUID)
	@echo "Extension enabled"

# Disable extension
.PHONY: disable
disable:
	gnome-extensions disable $(UUID)
	@echo "Extension disabled"

# Restart GNOME Shell
.PHONY: restart-shell
restart-shell:
	@echo "Restarting GNOME Shell..."
	dbus-send --print-reply --dest=org.gnome.Shell /org/gnome/Shell org.gnome.Shell.Eval string:'Meta.restart("Restarting…")'

# Check extension status
.PHONY: status
status:
	gnome-extensions info $(UUID) || echo "Extension not installed"

# Create distribution package
.PHONY: dist
dist: clean
	@echo "Creating distribution package..."
	tar -czf menubarping-gnome-extension.tar.gz \
		extension.js metadata.json prefs.js prefs.xml \
		menubarping.vala Makefile README.md \
		schemas/*.gschema.xml icons/*.svg
	@echo "Created menubarping-gnome-extension.tar.gz"

# Development targets
.PHONY: dev-install
dev-install: install restart-shell

.PHONY: watch
watch:
	@echo "Watching for changes... (Ctrl+C to stop)"
	while true; do \
		inotifywait -e modify,create,delete . 2>/dev/null && \
		make install && \
		echo "Changes installed - restart shell to see effects"; \
	done

# Help target
.PHONY: help
help:
	@echo "MenuBarPing GNOME Extension Build System"
	@echo ""
	@echo "Targets:"
	@echo "  all          - Build the Vala binary"
	@echo "  install      - Install extension and binary"
	@echo "  uninstall    - Remove extension and binary"
	@echo "  clean        - Remove build artifacts"
	@echo "  enable       - Enable the extension"
	@echo "  disable      - Disable the extension"
	@echo "  restart-shell - Restart GNOME Shell"
	@echo "  status       - Check extension status"
	@echo "  dist         - Create distribution package"
	@echo "  dev-install  - Install and restart shell"
	@echo "  watch        - Watch for changes and auto-install"
	@echo "  help         - Show this help message"
	@echo ""
	@echo "Installation directory: $(INSTALL_DIR)"
	@echo "Binary directory: $(BIN_DIR)"

# Check dependencies
.PHONY: check-deps
check-deps:
	@echo "Checking dependencies..."
	@which valac > /dev/null || (echo "Error: valac not found. Install with: sudo apt install valac" && exit 1)
	@pkg-config --exists gtk4 || (echo "Error: gtk4 development files not found. Install with: sudo apt install libgtk-4-dev" && exit 1)
	@pkg-config --exists libsoup-3.0 || (echo "Error: libsoup-3.0 development files not found. Install with: sudo apt install libsoup-3.0-dev" && exit 1)
	@pkg-config --exists json-glib-1.0 || (echo "Error: json-glib development files not found. Install with: sudo apt install libjson-glib-dev" && exit 1)
	@pkg-config --exists libnotify || (echo "Error: libnotify development files not found. Install with: sudo apt install libnotify-dev" && exit 1)
	@which gnome-extensions > /dev/null || (echo "Error: gnome-extensions CLI not found" && exit 1)
	@echo "All dependencies satisfied!"