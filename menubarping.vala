using GLib;
using Soup;
using Json;
using Notify;

public struct PingResult {
    public string name;
    public bool is_up;
    public string? ip;
}

public class MenuBarPing : GLib.Object {
    private MainLoop loop;
    private Soup.Session session;
    private Notify.Notification notification;
    private string country = "!?";
    private string public_ip = "255.255.255.255";
    private PingResult[] statuses = {};
    private bool vpn_not_active = false;
    private bool internet_status = false;
    private string[] vpn_risk_countries = {"ru", "kz", "cn"};
    
    // Configuration
    private int ping_interval = 10;
    private int ignored_timeouts = 1;
    private bool include_apple_check = true;
    private bool include_microsoft_check = true;
    private bool include_router_check = false;
    private bool include_vpn_check = true;
    private string[] custom_domains = {};
    
    private int ping_timeout_seconds = 20;
    private bool first_iteration = true;
    private int failed_runs = 0;
    private uint64 last_country_update = 0;

    public static int main (string[] args) {
        var app = new MenuBarPing();
        return app.run(args);
    }

    public int run(string[] args) {
        // Parse command line arguments
        parse_arguments(args);
        
        // Initialize
        Notify.init("MenuBarPing");
        session = new Soup.Session();
        
        // Start main loop
        loop = new MainLoop();
        Timeout.add_seconds(1, start_monitoring);
        loop.run();
        
        return 0;
    }

    private void parse_arguments(string[] args) {
        for (int i = 1; i < args.length; i++) {
            switch (args[i]) {
                case "--interval":
                    if (i + 1 < args.length) {
                        ping_interval = int.parse(args[++i]);
                    }
                    break;
                case "--ignored-timeouts":
                    if (i + 1 < args.length) {
                        ignored_timeouts = int.parse(args[++i]);
                    }
                    break;
                case "--apple-check":
                    include_apple_check = true;
                    break;
                case "--microsoft-check":
                    include_microsoft_check = true;
                    break;
                case "--router-check":
                    include_router_check = true;
                    break;
                case "--vpn-check":
                    include_vpn_check = true;
                    break;
                case "--domain":
                    if (i + 1 < args.length) {
                        custom_domains += args[++i];
                    }
                    break;
            }
        }
    }

    private bool start_monitoring() {
        if (first_iteration) {
            send_notification("ping_", "Please, wait...", "Check is running.", Notify.Urgency.LOW);
        }
        
        // Run monitoring in background
        run_monitoring.begin();
        
        // Schedule next run
        Timeout.add_seconds(ping_interval, start_monitoring);
        return false; // Don't repeat this specific timeout
    }

    private async void run_monitoring() {
        try {
            // Update IP and country (cached for 1 hour)
            yield update_ip_and_country();
            
            // Get targets and ping them
            var targets = make_targets();
            var results = yield ping_targets(targets);
            statuses = results;
            
            // Calculate status
            int up_count = 0;
            foreach (var result in results) {
                if (result.is_up) up_count++;
            }
            int total = results.length > 0 ? results.length : 1;
            
            // Determine notifications and status
            if (up_count < total - ignored_timeouts) {
                failed_runs++;
                if (failed_runs > 1) {
                    send_notification("ping_", "Something is wrong!", 
                        @"$up_count domains of $total is online.", Notify.Urgency.NORMAL);
                }
                internet_status = false;
            } else if (up_count < total) {
                failed_runs++;
                if (failed_runs > 1) {
                    send_notification("ping_", "Just one timeout, worry?", 
                        @"$up_count domains of $total is online.", Notify.Urgency.NORMAL);
                }
                internet_status = false;
            } else {
                if (!internet_status) {
                    send_notification("ping_", 
                        first_iteration ? "You are online!" : "You are back online!", 
                        @"All $total domains is online.", Notify.Urgency.LOW);
                }
                internet_status = true;
                failed_runs = 0;
            }
            
            first_iteration = false;
            
            // Output status to stdout for the extension to read
            output_status();
            
        } catch (Error e) {
            stderr.printf(@"Error in monitoring: %s\n", e.message);
        }
    }

    private async void update_ip_and_country() {
        uint64 now = get_real_time() / 1000000; // Convert to seconds
        if (now - last_country_update < 3600) { // 1 hour cache
            return; // Use cached values
        }
        
        try {
            // Get public IP
            var message = new Soup.Message("GET", "https://api.ipify.org");
            var bytes = yield session.send_and_read_async(message, Priority.DEFAULT, null);
            string ip = (string) bytes.get_data();
            ip = ip.strip();
            
            if (ip.length > 0) {
                public_ip = ip;
                
                // Get country from IP
                string url = @"https://ipinfo.io/$(ip)/json";
                message = new Soup.Message("GET", url);
                bytes = yield session.send_and_read_async(message, Priority.DEFAULT, null);
                string json_str = (string) bytes.get_data();
                
                var parser = new Json.Parser();
                parser.load_from_data(json_str);
                var root = parser.get_root().get_object();
                
                if (root.has_member("country")) {
                    string found_country = root.get_string_member("country");
                    country = found_country.length == 2 ? found_country.up() : @"$(country.substring(0,2))?";
                    vpn_not_active = include_vpn_check && 
                                   (found_country.down() in vpn_risk_countries);
                    last_country_update = now;
                }
            }
        } catch (Error e) {
            stderr.printf(@"Error getting IP/Country: %s\n", e.message);
        }
    }

    private string[] make_targets() {
        string[] targets = {};
        
        // Add custom domains
        foreach (var domain in custom_domains) {
            targets += domain;
        }
        
        // Add default Google DNS
        targets += "8.8.8.8";
        
        // Add router if enabled
        if (include_router_check) {
            targets += "192.168.1.1";
        }
        
        // Add Apple and Microsoft checks if enabled
        if (include_apple_check) {
            targets += "APPLE";
        }
        if (include_microsoft_check) {
            targets += "MICROSOFT";
        }
        
        return targets;
    }

    private async PingResult[] ping_targets(string[] targets) {
        PingResult[] results = {};

        foreach (var target in targets) {
            results += yield ping_single(target);
        }
        
        return results;
    }

    private async PingResult ping_single(string target) {
        if (target == "APPLE") {
            bool success = yield check_apple();
            return PingResult() { name = "Apple", is_up = success, ip = null };
        } else if (target == "MICROSOFT") {
            bool success = yield check_microsoft();
            return PingResult() { name = "Microsoft", is_up = success, ip = null };
        } else {
            var result = yield ping_host(target, ping_timeout_seconds);
            return result;
        }
    }

    private async PingResult ping_host(string host, int timeout_seconds) {
        string? ip = null;
        bool is_up = false;
        
        try {
            string cmd = @"ping -c 1 -W $(timeout_seconds) $(host)";
            int exit_code = 0;
            try {
                Process.spawn_command_line_sync(cmd, null, null, out exit_code);
            } catch (Error e) {
                exit_code = 1;
            }
            is_up = exit_code == 0;
            
            if (is_up) {
                // Try to get IP from ping output
                string cmd_ip = @"ping -c 1 $(host) | grep PING | cut -d'(' -f2 | cut -d')' -f1";
                ip = get_ip_from_host(host);
            }
        } catch (Error e) {
            stderr.printf(@"Error pinging $(host): %s\n", e.message);
        }
        
        return PingResult() { name = host, is_up = is_up, ip = ip };
    }

    private string? get_ip_from_host(string host) {
        try {
            string cmd = @"getent hosts $(host) | head -1 | tr -s '[:space:]' ' ' | cut -d' ' -f1";
            string output;
            int exit_code;
            Process.spawn_command_line_sync(cmd, out output, null, out exit_code);
            if (exit_code == 0) {
                return output.strip();
            }
        } catch (Error e) {
            // Ignore
        }
        return null;
    }

    private async bool check_apple() {
        try {
            var message = new Soup.Message("GET", "http://captive.apple.com/hotspot-detect.html");
            var bytes = yield session.send_and_read_async(message, Priority.DEFAULT, null);
            string body = (string) bytes.get_data();
            return "Success" in body;
        } catch (Error e) {
            return false;
        }
    }

    private async bool check_microsoft() {
        try {
            var message = new Soup.Message("GET", "http://www.msftncsi.com/ncsi.txt");
            var bytes = yield session.send_and_read_async(message, Priority.DEFAULT, null);
            string body = (string) bytes.get_data();
            return body.strip() == "Microsoft NCSI";
        } catch (Error e) {
            return false;
        }
    }

    private void send_notification(string title, string subtitle, string message, Notify.Urgency urgency) {
        try {
            var notification = new Notify.Notification(title, @"$(subtitle)\n$(message)", null);
            notification.set_urgency(urgency);
            notification.show();
        } catch (Error e) {
            stderr.printf(@"Error sending notification: %s\n", e.message);
        }
    }

    private void output_status() {
        var builder = new Json.Builder();
        builder.begin_object();
        
        builder.set_member_name("country");
        builder.add_string_value(country);
        
        builder.set_member_name("publicIP");
        builder.add_string_value(public_ip);
        
        builder.set_member_name("vpnNotActive");
        builder.add_boolean_value(vpn_not_active);
        
        builder.set_member_name("internetStatus");
        builder.add_boolean_value(internet_status);
        
        builder.set_member_name("statuses");
        builder.begin_array();
        foreach (var status in statuses) {
            builder.begin_object();
            builder.set_member_name("name");
            builder.add_string_value(status.name);
            builder.set_member_name("isUp");
            builder.add_boolean_value(status.is_up);
            if (status.ip != null) {
                builder.set_member_name("ip");
                builder.add_string_value(status.ip);
            }
            builder.end_object();
        }
        builder.end_array();
        
        builder.end_object();
        
        var generator = new Json.Generator();
        var root = builder.get_root();
        generator.set_root(root);
        string json_str = generator.to_data(null);
        
        stdout.printf("%s\n", json_str);
        stdout.flush();
    }
}
