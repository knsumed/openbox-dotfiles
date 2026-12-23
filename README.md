# Openbox dotfiles

A soft, rounded Openbox (X11) desktop: floating bar and dock, widgets, launcher, settings app, lock and login screens. The interface is written in QML ([Quickshell](https://quickshell.org)), the program behind it in Rust.

Works on **Arch**, **Fedora 43** and **Debian 13**.

## Install

```sh
git clone https://github.com/knsumed/openbox-dotfiles
cd openbox-dotfiles
./install.sh
```

The Jinx wallpaper and lock picture are included, with ten more wallpapers. To use your own: `./install.sh --wallpaper FILE --lock FILE`. The script lists what it installs and asks before it starts. The login screen is a separate question. Then log out and choose the **Openbox** session.

Run the script again to update. `./install.sh --uninstall` puts your previous files back. Every file it replaces is copied to `~/.local/share/dots/backup` first.

## Shortcuts

| Keys | Action |
|---|---|
| Super + Space | Applications |
| Super + H | Settings |
| Super + A | Close window |
| Super + W | Wallpapers |
| Super + Escape | Power menu |
| Super + L | Lock |
| Super + Enter | Terminal |
| Super + ← / → | Previous / next desktop |
| Super + P | Play / pause |

Change them in Settings > Keybinds. Click the status pill in the bar for the quick panel. Right-click an application in the launcher to pin it to the dock. In the wallpaper screen, press A to add a picture.

## Settings

Everything is in the settings app: screens (resolution, Hz, position, on/off), themes, sound and brightness, Wi-Fi and Bluetooth, shortcuts, widgets, bar and dock. It is all saved in `~/.config/dots/config.toml`, which you can also edit by hand.

Colours come from your wallpaper, or from a fixed palette: Jinx, Catppuccin, Gruvbox, Nord, Rosé Pine, Tokyo Night, Everforest. They also apply to Openbox, GTK, kitty, Discord (Vencord or Vesktop: enable `dots.css` in its themes) and Spotify (Spicetify: `spicetify config current_theme Dots && spicetify apply`).

Your own additions belong in `~/.config/openbox/autostart.local` and `~/.config/kitty/local.conf`, which updates never touch.

Lyrics come from `.lrc` files next to your music or in `~/.local/share/dots/lyrics`, then from [lrclib.net](https://lrclib.net), which receives the title, artist, album and length of the song.

## Development

```sh
cargo test --manifest-path dots/Cargo.toml
docker run --rm -v "$PWD:/repo:ro" archlinux:latest bash /repo/tests/install.sh   # also fedora:43, debian:trixie
```

## Credits

The pictures in `pictures/` show Jinx from Arcane / League of Legends, which belong to Riot Games and their artists. This is a fan project, not affiliated with Riot Games.

Look inspired by Serpantinum. Icons: [Mignon](https://github.com/igorfmoraes/Mignon-icon-theme) (AGPL-3.0), downloaded from its author at install time. Font: [Outfit](https://github.com/Outfitio/Outfit-Fonts) (OFL, `fonts/OFL.txt`). Lock screen: [betterlockscreen](https://github.com/betterlockscreen/betterlockscreen) and [i3lock-color](https://github.com/Raymo111/i3lock-color).
