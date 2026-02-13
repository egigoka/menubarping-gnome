import GObject from 'gi://GObject';
import Gtk from 'gi://Gtk';
import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import { ExtensionPreferences } from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

class MenuBarPingPreferences extends ExtensionPreferences {
    _settings;
    _domainListStore;
    _domainSelection;

    fillPreferencesWindow(window) {
        this._settings = this.getSettings('org.gnome.shell.extensions.menubarping');
        
        const page = new Adw.PreferencesPage();
        
        // Status Section
        const statusGroup = new Adw.PreferencesGroup({
            title: 'Status',
            description: 'Current connectivity status'
        });
        
        // Status labels
        const countryRow = new Adw.ActionRow({
            title: 'Country',
            subtitle: 'Loading...'
        });
        statusGroup.add(countryRow);
        
        const ipRow = new Adw.ActionRow({
            title: 'Public IP',
            subtitle: 'Loading...'
        });
        statusGroup.add(ipRow);
        
        const vpnRow = new Adw.ActionRow({
            title: 'VPN',
            subtitle: 'Loading...'
        });
        statusGroup.add(vpnRow);
        
        page.add(statusGroup);
        
        // Settings Section
        const settingsGroup = new Adw.PreferencesGroup({
            title: 'Settings',
            description: 'Configure monitoring behavior'
        });
        
        // Apple check toggle
        const appleToggle = new Adw.SwitchRow({
            title: 'Include Apple check',
            subtitle: 'Check Apple captive portal detection endpoint'
        });
        this._settings.bind('include-apple-check', appleToggle, 'active', Gio.SettingsBindFlags.DEFAULT);
        settingsGroup.add(appleToggle);
        
        // Microsoft check toggle
        const microsoftToggle = new Adw.SwitchRow({
            title: 'Include Microsoft check',
            subtitle: 'Check Microsoft NCSI endpoint'
        });
        this._settings.bind('include-microsoft-check', microsoftToggle, 'active', Gio.SettingsBindFlags.DEFAULT);
        settingsGroup.add(microsoftToggle);
        
        // Router check toggle
        const routerToggle = new Adw.SwitchRow({
            title: 'Include router',
            subtitle: 'Ping the default router (192.168.1.1)'
        });
        this._settings.bind('include-router-check', routerToggle, 'active', Gio.SettingsBindFlags.DEFAULT);
        settingsGroup.add(routerToggle);
        
        // VPN safety check toggle
        const vpnToggle = new Adw.SwitchRow({
            title: 'VPN safety check',
            subtitle: 'Show VPN status for restricted countries'
        });
        this._settings.bind('include-vpn-check', vpnToggle, 'active', Gio.SettingsBindFlags.DEFAULT);
        settingsGroup.add(vpnToggle);
        
        // Ping interval
        const intervalRow = new Adw.ComboRow({
            title: 'Ping interval',
            subtitle: 'How often to check connectivity',
            model: this._createIntervalModel()
        });
        intervalRow.connect('notify::selected-item', () => {
            const values = [1, 5, 10, 30, 60];
            this._settings.set_int('ping-interval', values[intervalRow.selected]);
        });
        this._updateIntervalRow(intervalRow);
        this._settings.connect(`changed::ping-interval`, () => this._updateIntervalRow(intervalRow));
        settingsGroup.add(intervalRow);
        
        // Ignored timeouts
        const ignoredSpin = new Adw.SpinRow({
            title: 'Ignored timeouts',
            subtitle: 'How many consecutive failures to ignore',
            adjustment: new Gtk.Adjustment({
                lower: 0,
                upper: 5,
                step_increment: 1,
                value: this._settings.get_int('ignored-timeouts')
            })
        });
        this._settings.bind('ignored-timeouts', ignoredSpin.adjustment, 'value', Gio.SettingsBindFlags.DEFAULT);
        settingsGroup.add(ignoredSpin);
        
        page.add(settingsGroup);
        
        // Custom Domains Section
        const domainsGroup = new Adw.PreferencesGroup({
            title: 'Custom Domains',
            description: 'Additional hostnames to ping'
        });
        
        // Add domain row
        const addDomainBox = new Gtk.Box({
            orientation: Gtk.Orientation.HORIZONTAL,
            spacing: 6
        });
        
        const domainEntry = new Gtk.Entry({
            placeholder_text: 'Enter hostname (e.g., example.com)',
            hexpand: true
        });
        domainEntry.connect('activate', () => this._addDomain(domainEntry));
        
        const addButton = new Gtk.Button({
            label: 'Add',
            sensitive: false
        });
        addButton.connect('clicked', () => this._addDomain(domainEntry));
        
        domainEntry.connect('changed', () => {
            addButton.sensitive = domainEntry.text.trim().length > 0;
        });
        
        addDomainBox.append(domainEntry);
        addDomainBox.append(addButton);
        
        const addRow = new Adw.ActionRow();
        addRow.set_child(addDomainBox);
        domainsGroup.add(addRow);
        
        // Domains list
        this._domainListStore = new Gio.ListStore({ item_type: DomainItem });
        this._domainSelection = new Gtk.NoSelection({ model: this._domainListStore });
        
        const domainList = new Gtk.ListView({
            model: this._domainSelection,
            single_click_activate: true
        });
        
        const domainFactory = new Gtk.SignalListItemFactory();
        domainFactory.connect('setup', (factory, list_item) => {
            const label = new Gtk.Label({ xalign: 0 });
            list_item.set_child(label);
        });
        domainFactory.connect('bind', (factory, list_item) => {
            const label = list_item.get_child();
            const item = list_item.get_item();
            label.label = item.domain;
        });
        domainList.set_factory(domainFactory);
        
        domainList.connect('activate', (list_view, position) => {
            this._removeDomain(position);
        });
        
        const domainRow = new Adw.ExpanderRow({
            title: 'Custom domains list',
            subtitle: 'Click on items to remove them'
        });
        domainRow.add_row(domainList);
        domainsGroup.add(domainRow);
        
        page.add(domainsGroup);
        
        window.add(page);
        window.set_default_size(600, 700);
        
        // Update domain list
        this._updateDomainList();
        this._settings.connect(`changed::custom-domains`, () => this._updateDomainList());
        
        // Setup status updates
        this._setupStatusUpdates(countryRow, ipRow, vpnRow);
    }
    
    _createIntervalModel() {
        const model = new Gtk.StringList();
        model.append('1s');
        model.append('5s');
        model.append('10s');
        model.append('30s');
        model.append('60s');
        return model;
    }
    
    _updateIntervalRow(row) {
        const value = this._settings.get_int('ping-interval');
        const values = [1, 5, 10, 30, 60];
        const index = values.indexOf(value);
        if (index !== -1) {
            row.selected = index;
        }
    }
    
    _addDomain(entry) {
        const domain = entry.text.trim();
        if (domain.length === 0) return;
        
        const domains = this._settings.get_strv('custom-domains');
        if (!domains.includes(domain)) {
            domains.push(domain);
            this._settings.set_strv('custom-domains', domains);
        }
        entry.text = '';
    }
    
    _removeDomain(position) {
        const domains = this._settings.get_strv('custom-domains');
        domains.splice(position, 1);
        this._settings.set_strv('custom-domains', domains);
    }
    
    _updateDomainList() {
        this._domainListStore.remove_all();
        const domains = this._settings.get_strv('custom-domains');
        domains.forEach(domain => {
            this._domainListStore.append(new DomainItem(domain));
        });
    }
    
    _setupStatusUpdates(countryRow, ipRow, vpnRow) {
        // Update status periodically
        const updateStatus = () => {
            try {
                const proc = Gio.Subprocess.new(
                    ['/home/user/.local/bin/menubarping', '--status-once'],
                    Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE
                );
                
                proc.communicate_utf8_async(null, null, (source, result) => {
                    try {
                        const [, stdout] = source.communicate_utf8_finish(result);
                        if (stdout) {
                            const data = JSON.parse(stdout);
                            countryRow.subtitle = data.country;
                            ipRow.subtitle = data.publicIP;
                            vpnRow.subtitle = data.vpnNotActive ? '💀 not active' : '🥽 active';
                        }
                    } catch (e) {
                        // Ignore errors in status updates
                    }
                });
            } catch (e) {
                // Ignore if binary not available
            }
        };
        
        updateStatus();
        GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 5, updateStatus);
    }
}

class DomainItem extends GObject.Object {
    constructor(domain) {
        super();
        this.domain = domain;
    }
}

export default class MenuBarPingPrefs extends MenuBarPingPreferences {
    fillPreferencesWindow(window) {
        super.fillPreferencesWindow(window);
    }
}