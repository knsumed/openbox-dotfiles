mod config;
mod fetch;
mod keybinds;
mod lyrics;
mod record;
mod render;
mod screens;
mod server;
mod system;
mod theme;
mod x11;

const HELP: &str = "dots: background program of the desktop

  dots daemon         run it (started with the session)
  dots shell          start the interface
  dots ui <panel>     open launcher, wallpapers, settings, power or quick
  dots lock           lock the screen
  dots fetch          system summary
  dots apply          write the theme files once
  dots send '<json>'  send a raw command";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let r = match args[..] {
        ["daemon"] => server::daemon(),
        ["shell"] => system::shell(),
        ["ui", action] => server::client(&serde_json::json!({ "cmd": "ui", "action": action }).to_string()),
        ["send", line] => server::client(line),
        ["lock"] => system::lock(),
        ["fetch"] => {
            fetch::print();
            Ok(())
        }
        ["apply"] => config::Config::load(&config::path()).and_then(|c| {
            let c = config::Config { wallpaper: system::resolve(&c), ..c };
            let mut e = render::apply(&c, &theme::colors(&c).0);
            e.extend(server::write_keybinds(&c).err());
            if e.is_empty() { Ok(()) } else { Err(e.join("\n")) }
        }),
        _ => {
            println!("{HELP}");
            Ok(())
        }
    };
    if let Err(e) = r {
        eprintln!("{e}");
        std::process::exit(1);
    }
}
