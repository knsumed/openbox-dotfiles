use std::fs;

fn uptime() -> String {
    let s = fs::read_to_string("/proc/uptime").ok().and_then(|s| s.split('.').next()?.parse::<u64>().ok()).unwrap_or(0);
    let (d, h, m) = (s / 86400, s / 3600 % 24, s / 60 % 60);
    if d > 0 { format!("{d} d {h} h") } else if h > 0 { format!("{h} h {m} min") } else { format!("{m} min") }
}
fn memory() -> String {
    let info = fs::read_to_string("/proc/meminfo").unwrap_or_default();
    let kb = |k: &str| info.lines().find(|l| l.starts_with(k)).and_then(|l| l.split_whitespace().nth(1)?.parse::<f64>().ok()).unwrap_or(0.0);
    let (t, a) = (kb("MemTotal:"), kb("MemAvailable:"));
    format!("{:.1} / {:.1} GiB", (t - a) / 1048576.0, t / 1048576.0)
}
fn os() -> String {
    let s = fs::read_to_string("/etc/os-release").unwrap_or_default();
    s.lines().find_map(|l| l.strip_prefix("PRETTY_NAME=")).unwrap_or("Linux").trim_matches('"').into()
}

pub fn print() {
    let art = ["   .-~~-.-~~-.   ", "  (   .---.   )  ", " (  /  .-.  \\  ) ", "(  |  ( o )  |  )", " (  \\  '-'  /  ) ", "  (   '---'   )  ", "   '-..-''-..-'  "];
    let user = std::env::var("USER").unwrap_or_else(|_| "user".into());
    let host = fs::read_to_string("/etc/hostname").unwrap_or_default();
    let rows = [
        format!("\x1b[1;34m{user}\x1b[0m@\x1b[1;34m{}\x1b[0m", host.trim()),
        format!("\x1b[33mos\x1b[0m         {}", os()),
        "\x1b[33mwm\x1b[0m         Openbox".into(),
        "\x1b[33mshell ui\x1b[0m   Quickshell".into(),
        format!("\x1b[33muptime\x1b[0m     {}", uptime()),
        format!("\x1b[33mmemory\x1b[0m     {}", memory()),
        "\x1b[30m● \x1b[90m● \x1b[37m● \x1b[97m● \x1b[34m● \x1b[35m●\x1b[0m".into(),
    ];
    println!();
    for (a, r) in art.iter().zip(rows) {
        println!("  \x1b[34m{a}\x1b[0m   {r}");
    }
    println!();
}
