import GObject from 'gi://GObject';
import St from 'gi://St';
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import GioUnix from 'gi://GioUnix';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';

class MenuBarPing extends PanelMenu.Button {
    _settings;
    _statusLabel;
    _monitorProcess;
    _dbusConnection = null;
    _dbusId = null;
    _dbusNameId = null;
    _currentStatus = {
        country: '!?',
        publicIP: '255.255.255.255',
        statuses: [],
        vpnNotActive: false,
        internetStatus: false
    };

    constructor(settings) {
        super(0.0, 'MenuBarPing', false);
        this._settings = settings;
        
        this._statusLabel = new St.Label({
            text: 'MP',
            y_align: Clutter.ActorAlign.CENTER
        });
        this.add_child(this._statusLabel);
        
        this._buildMenu();
        this._startMonitoring();
        
        this._settings.connect('changed', () => {
            this._restartMonitoring();
        });
        
        this._registerDbus();
    }

    _buildMenu() {
        // Status section
        this._statusSection = new PopupMenu.PopupMenuSection();
        this.menu.addMenuItem(this._statusSection);
        
        this.menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        
        // Settings button
        const settingsItem = new PopupMenu.PopupMenuItem('Settings');
        settingsItem.connect('activate', () => {
            this._openSettings();
        });
        this.menu.addMenuItem(settingsItem);
        
        // Quit button  
        const quitItem = new PopupMenu.PopupMenuItem('Quit');
        quitItem.connect('activate', () => {
            this._quit();
        });
        this.menu.addMenuItem(quitItem);
        
        this._updateMenu();
    }

    _updateMenu() {
        // Clear existing status items
        this._statusSection.removeAll();
        
        // Add current status
        const countryItem = new PopupMenu.PopupMenuItem(`Country: ${this._currentStatus.country}`);
        countryItem.setSensitive(false);
        this._statusSection.addMenuItem(countryItem);
        
        const ipItem = new PopupMenu.PopupMenuItem(`Public IP: ${this._currentStatus.publicIP}`);
        ipItem.setSensitive(false);
        this._statusSection.addMenuItem(ipItem);
        
        const vpnItem = new PopupMenu.PopupMenuItem(
            `VPN: ${this._currentStatus.vpnNotActive ? '💀 not active' : '🥽 active'}`
        );
        vpnItem.setSensitive(false);
        this._statusSection.addMenuItem(vpnItem);
        
        if (this._currentStatus.statuses.length === 0) {
            const loadingItem = new PopupMenu.PopupMenuItem('Checks: running...');
            loadingItem.setSensitive(false);
            this._statusSection.addMenuItem(loadingItem);
        } else {
            this._currentStatus.statuses.forEach(status => {
                const statusItem = new PopupMenu.PopupMenuItem(
                    `${status.isUp ? '🟢' : '💔'} ${status.name}${status.ip ? ` (${status.ip})` : ''}`
                );
                statusItem.setSensitive(false);
                this._statusSection.addMenuItem(statusItem);
            });
        }
    }

    _updateTitle() {
        const connectivity = this._getConnectivityEmoji();
        const vpnEmoji = this._getVPNNnly();
        const title = `${this._getFlagEmoji(this._currentStatus.country)} ${connectivity}${vpnEmoji}`;
        this._statusLabel.text = title;
    }

    _getConnectivityEmoji() {
        if (this._currentStatus.statuses.length === 0) {
            return '…';
        }
        if (this._currentStatus.statuses.every(s => s.isUp)) {
            return '✅';
        }
        return this._currentStatus.statuses.map(s => s.isUp ? '🟢' : '💔').join('');
    }

    _getVPNNnly() {
        if (!this._settings.get_boolean('include-vpn-check')) {
            return '';
        }
        return this._currentStatus.vpnNotActive ? '💀' : '🥽';
    }

    _getFlagEmoji(countryCode) {
        const normalized = countryCode.trim().toUpperCase();
        if (normalized.length !== 2 || !/^[A-Z]{2}$/.test(normalized)) {
            return '🏳️';
        }
        
        // Convert country code to flag emoji
        const codePoints = [...normalized].map(char => 127397 + char.charCodeAt(0));
        return String.fromCodePoint(...codePoints);
    }

    _startMonitoring() {
        const spawnArgs = [
            '/home/user/.local/bin/menubarping',
            '--interval', this._settings.get_int('ping-interval').toString(),
            '--ignored-timeouts', this._settings.get_int('ignored-timeouts').toString(),
        ];
        
        if (this._settings.get_boolean('include-apple-check')) {
            spawnArgs.push('--apple-check');
        }
        if (this._settings.get_boolean('include-microsoft-check')) {
            spawnArgs.push('--microsoft-check');
        }
        if (this._settings.get_boolean('include-router-check')) {
            spawnArgs.push('--router-check');
        }
        if (this._settings.get_boolean('include-vpn-check')) {
            spawnArgs.push('--vpn-check');
        }
        
        const customDomains = this._settings.get_strv('custom-domains');
        customDomains.forEach(domain => {
            spawnArgs.push('--domain', domain);
        });

        try {
            const [success, pid, stdin, stdout, stderr] = GLib.spawn_async_with_pipes(
                null,
                spawnArgs,
                null,
                GLib.SpawnFlags.DO_NOT_REAP_CHILD,
                null
            );

            if (!success) {
                log('MenuBarPing: Failed to spawn process');
                return;
            }

            log(`MenuBarPing: Spawned process with pid ${pid}`);

            const outputStream = new GioUnix.InputStream({
                fd: stdout,
                close_fd: true
            });

            const stdoutStream = new Gio.DataInputStream({
                base_stream: outputStream
            });
            
            this._readStatus(stdoutStream);
        } catch (e) {
            logError(e, 'MenuBarPing: Failed to start monitoring');
        }
    }

    _readStatus(stdout) {
        stdout.read_line_async(GLib.PRIORITY_DEFAULT, null, (stream, result) => {
            try {
                const [line] = stream.read_line_finish_utf8(result);
                if (line !== null) {
                    log(`MenuBarPing: Received line: ${line.substring(0, 100)}`);
                    try {
                        const data = JSON.parse(line);
                        log('MenuBarPing: Parsed JSON successfully');
                        this._updateStatus(data);
                    } catch (e) {
                        // Ignore non-JSON lines (ping stats, etc)
                        log(`MenuBarPing: Non-JSON line, ignoring`);
                    }
                }
                this._readStatus(stdout); // Continue reading
            } catch (e) {
                logError(e, 'MenuBarPing: Failed to read status');
                // Try to continue reading anyway
                this._readStatus(stdout);
            }
        });
    }

    _updateStatus(data) {
        this._currentStatus = data;
        this._updateTitle();
        this._updateMenu();
    }

    _restartMonitoring() {
        if (this._monitorProcess) {
            this._monitorProcess.force_exit();
        }
        this._startMonitoring();
    }

    _openSettings() {
        const extension = Extension.lookupByUUID('menubarping@local');
        if (extension) {
            extension.openPreferences();
        }
    }

    _quit() {
        if (this._monitorProcess) {
            this._monitorProcess.force_exit();
        }
        this._unregisterDbus();
        this.destroy();
    }

    _registerDbus() {
        try {
            const nodeInfo = Gio.DBusNodeInfo.new_for_xml(`
                <node>
                    <interface name="org.gnome.extensions.menubarping">
                        <method name="GetStatus">
                            <arg type="s" name="status" direction="out"/>
                        </method>
                    </interface>
                </node>
            `);
            
            this._dbusConnection = Gio.DBus.session;
            
            this._dbusId = this._dbusConnection.register_object(
                '/org/gnome/extensions/menubarping',
                nodeInfo.interfaces[0],
                (connection, sender, objectPath, interfaceName, methodName, parameters, invocation) => {
                    if (methodName === 'GetStatus') {
                        const status = JSON.stringify(this._currentStatus);
                        invocation.return_value(new GLib.Variant('(s)', [status]));
                    }
                },
                null,
                null
            );
            
            this._dbusNameId = Gio.bus_own_name(
                Gio.BusType.SESSION,
                'org.gnome.extensions.menubarping',
                Gio.BusNameOwnerFlags.NONE,
                (connection, name) => {
                    log('MenuBarPing: Acquired D-Bus name');
                },
                (connection, name) => {
                    log('MenuBarPing: Lost D-Bus name');
                },
                null
            );
            
            log('MenuBarPing: D-Bus registered successfully');
        } catch (e) {
            logError(e, 'MenuBarPing: Failed to register D-Bus');
        }
    }

    _unregisterDbus() {
        try {
            if (this._dbusNameId) {
                Gio.bus_unown_name(this._dbusNameId);
                this._dbusNameId = null;
            }
            if (this._dbusConnection && this._dbusId) {
                this._dbusConnection.unregister_object(this._dbusId);
                this._dbusId = null;
            }
        } catch (e) {}
    }

    destroy() {
        if (this._monitorProcess) {
            this._monitorProcess.force_exit();
        }
        this._unregisterDbus();
        super.destroy();
    }
}

GObject.registerClass(MenuBarPing);

export default class MenuBarPingExtension extends Extension {
    _indicator;

    enable() {
        this._settings = this.getSettings('org.gnome.shell.extensions.menubarping');
        this._indicator = new MenuBarPing(this._settings);
        Main.panel.addToStatusArea('menubarping', this._indicator);
    }

    disable() {
        if (this._indicator) {
            this._indicator.destroy();
            this._indicator = null;
        }
    }
}
