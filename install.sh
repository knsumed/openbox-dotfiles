#!/usr/bin/env bash
# Installs the desktop on Arch, Fedora or Debian. Run it again to update.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/dots"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/dots"
BACKUP="$DATA/backup"
LIST="$BACKUP/files.txt"
NOW="$(date +%Y%m%d-%H%M%S)"
THEME=/usr/share/sddm/themes/dots
MARK='# added by dots'
YES=0 PACKAGES=1 LOGIN=ask UNINSTALL=0 WALLPAPER='' LOCK=''

say() { printf '\n\033[1;34m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*" >&2; }
die() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }
ask() { # ask <question>: yes with --yes, no without a terminal
  if ((YES)); then return 0; fi
  local a
  printf '\n\033[1m%s [y/N]\033[0m ' "$1"
  read -r a 2>/dev/null </dev/tty || return 1
  [[ $a == [yY]* ]]
}

usage() {
  cat <<'T'
Usage: ./install.sh [options]

  --wallpaper FILE   another desktop picture (default: pictures/wallpaper.jpg)
  --lock FILE        another lock and login picture (default: pictures/lock.jpg)
  --login            use the login screen (SDDM) without asking
  --no-login         leave the login screen alone
  --no-packages      do not install any system package
  --yes              answer yes to every question
  --uninstall        put your previous files back
T
}

while (($#)); do
  case $1 in
    --wallpaper | --lock)
      [[ -f ${2:-} ]] || die "$1 needs an existing picture"
      if [[ $1 == --lock ]]; then LOCK=$(realpath "$2"); else WALLPAPER=$(realpath "$2"); fi
      shift ;;
    --login) LOGIN=yes ;;
    --no-login) LOGIN=no ;;
    --no-packages) PACKAGES=0 ;;
    --yes) YES=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h | --help) usage; exit ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done
((EUID)) || die "Run this as your normal user. It asks for sudo when it needs it."

# ---------------------------------------------------------------- backup

# Remembers a file before its first change. Later runs keep that first copy.
track() {
  local f=$1
  mkdir -p "$BACKUP/original"
  touch "$LIST"
  if grep -qxF -e "old $f" -e "new $f" "$LIST"; then return; fi
  if [[ -e $f || -L $f ]]; then
    mkdir -p "$BACKUP/original$(dirname "$f")"
    cp -a "$f" "$BACKUP/original$f"
    echo "old $f" >>"$LIST"
  else
    echo "new $f" >>"$LIST"
  fi
}

# Keeps a dated copy of a version that is about to be replaced.
keep() {
  mkdir -p "$BACKUP/$1$(dirname "$2")"
  cp -a "$2" "$BACKUP/$1$2"
}

put() { # put <source> <destination>
  track "$2"
  if [[ -f $2 ]] && cmp -s "$1" "$2"; then return; fi
  if [[ -e $2 || -L $2 ]]; then keep "$NOW" "$2"; rm -f "$2"; fi
  mkdir -p "$(dirname "$2")"
  install -m644 "$1" "$2"
}

# Adds one line to a file of yours, first or last, and nothing else.
line() { # line first|last <file> <text>
  local where=$1 f=$2 text=$3
  if [[ -f $f ]] && grep -qxF "$text" "$f"; then return; fi
  mkdir -p "$(dirname "$f")"
  if [[ -e $f ]]; then keep "$NOW" "$f"; fi
  grep -qxF "line $f" "$LIST" || echo "line $f" >>"$LIST"
  if [[ $where == first ]]; then
    { echo "$text"; if [[ -e $f ]]; then cat "$f"; fi; } >"$f.dots" && cat "$f.dots" >"$f" && rm "$f.dots"
  else
    # shellcheck disable=SC1003
    if [[ -s $f && -n $(tail -c1 "$f") ]]; then text=$'\n'$text; fi
    echo "$text" >>"$f"
  fi
}

GTK_LINE='@import url("dots.css"); /* added by dots */'
SHELL_LINE="[ -r \"$DATA/prompt.sh\" ] && . \"$DATA/prompt.sh\" $MARK"

uninstall() {
  [[ -f $LIST ]] || die "Nothing to undo: $LIST does not exist."
  ask "Put your previous files back and remove the desktop?" || exit 1
  if command -v dots >/dev/null || [[ -x $HOME/.local/bin/dots ]]; then pkill -u "$UID" -x dots || true; fi
  local kind f n previous
  while read -r kind f; do
    case $kind in
      line)
        [[ -f $f ]] || continue
        keep "removed-$NOW" "$f"
        n=$(grep -nxF -m1 -e "$GTK_LINE" -e "$SHELL_LINE" "$f" | cut -d: -f1) || continue
        sed "${n}d" "$f" >"$f.dots" # unlike grep, sed adds no final line break
        cat "$f.dots" >"$f"
        rm "$f.dots"
        [[ -s $f ]] || rm "$f" ;;
      new | old)
        if [[ -e $f || -L $f ]]; then keep "removed-$NOW" "$f"; rm -rf "$f"; fi
        if [[ $kind == old ]]; then
          mkdir -p "$(dirname "$f")"
          cp -a "$BACKUP/original$f" "$f"
        fi ;;
    esac
  done <"$LIST"
  rm -rf "$DATA/shell" "$DATA/prompt.sh"
  if [[ -f $DATA/previous-look ]]; then
    while read -r kind f; do gsettings set org.gnome.desktop.interface "$kind" "$f" || true; done <"$DATA/previous-look"
    rm "$DATA/previous-look"
  fi

  if [[ -d $THEME || -e /etc/sddm.conf.d/zz-dots.conf || -e /usr/local/share/dots-lock ]]; then
    say "Removing the login theme and the lock program (sudo)"
    sudo rm -rf "$THEME" /etc/sddm.conf.d/zz-dots.conf
    if [[ -e /usr/local/share/dots-lock ]]; then
      while read -r f; do sudo rm -f "$f"; done </usr/local/share/dots-lock
      sudo rm /usr/local/share/dots-lock
    fi
  fi
  if [[ -f $DATA/previous-login ]]; then
    previous=$(<"$DATA/previous-login")
    if [[ -n $previous ]]; then
      set_login "$previous"
    else
      sudo systemctl disable sddm
    fi
    rm "$DATA/previous-login"
  fi
  # Last, so that a run stopped by a wrong password can be repeated.
  mv "$LIST" "$BACKUP/files-$NOW.txt"
  mv "$BACKUP/original" "$BACKUP/original-$NOW"
  say "Your previous files are back."
  echo "Kept: packages, your wallpapers and settings, and every backup in $BACKUP"
}

set_login() { # set_login <service, such as sddm.service>
  sudo systemctl enable --force "$1"
  if [[ -f /etc/X11/default-display-manager ]]; then
    local bin
    bin=$(command -v "$(basename "$1" .service)" || true)
    if [[ -n $bin ]]; then echo "$bin" | sudo tee /etc/X11/default-display-manager >/dev/null; fi
  fi
}

if ((UNINSTALL)); then uninstall; exit; fi

# ---------------------------------------------------------------- packages

# shellcheck disable=SC1091
. /etc/os-release
case " $ID ${ID_LIKE:-} " in
  *" arch "*) DISTRO=arch ;;
  *" fedora "*) DISTRO=fedora ;;
  *" debian "*) DISTRO=debian ;;
  *) die "This works on Arch, Fedora and Debian, not on ${PRETTY_NAME:-$ID}." ;;
esac

COMMON=(openbox picom kitty feh playerctl brightnessctl ddcutil xss-lock mate-polkit thunar sddm wireplumber bluez upower git curl gcc make autoconf automake bc)
case $DISTRO in
  arch) PKGS=("${COMMON[@]}" quickshell rust networkmanager pipewire-pulse bluez-utils qt6-svg qt6-imageformats ttf-jetbrains-mono
    imagemagick gtk-update-icon-cache xorg-server xorg-xinit xorg-xrandr xorg-xset xorg-xrdb xorg-xdpyinfo pkgconf
    cairo fontconfig libev libjpeg-turbo libxinerama libxkbcommon-x11 libxrandr pam xcb-util-image xcb-util-xrm) ;;
  fedora) PKGS=("${COMMON[@]}" quickshell cargo sddm-x11 mesa-dri-drivers NetworkManager-wifi pipewire-pulseaudio qt6-qtsvg qt6-qtimageformats jetbrains-mono-fonts
    ImageMagick gtk-update-icon-cache xorg-x11-server-Xorg xorg-x11-xinit xrandr xset xrdb xdpyinfo procps-ng pkgconf-pkg-config
    cairo-devel fontconfig-devel libev-devel libjpeg-turbo-devel libXinerama-devel libxkbcommon-devel libxkbcommon-x11-devel
    libXrandr-devel pam-devel xcb-util-image-devel xcb-util-xrm-devel) ;;
  debian) PKGS=("${COMMON[@]}" quickshell cargo libgl1-mesa-dri dbus-user-session network-manager wpasupplicant pipewire-audio libspa-0.2-bluetooth qt6-svg-plugins qt6-image-formats-plugins qt6-gtk-platformtheme
    qml6-module-qtquick-shapes qml6-module-qtquick-effects qml6-module-qtquick-dialogs fonts-jetbrains-mono procps
    imagemagick gtk-update-icon-cache xserver-xorg xinit x11-xserver-utils x11-utils pkg-config
    libcairo2-dev libfontconfig1-dev libev-dev libjpeg-dev libpam0g-dev libxcb-composite0-dev libxcb-image0-dev libxcb-randr0-dev
    libxcb-util-dev libxcb-xinerama0-dev libxcb-xkb-dev libxcb-xrm-dev libxkbcommon-dev libxkbcommon-x11-dev) ;;
esac

# The extras recommended by the login screen would bring all of KDE Plasma.
packages() {
  # rustup and PulseAudio exclude these packages, and pacman would stop there.
  if [[ $DISTRO == arch ]]; then
    local keep=() p
    for p in "${PKGS[@]}"; do
      if [[ $p == rust ]] && command -v cargo >/dev/null; then continue; fi
      if [[ $p == pipewire-pulse ]] && pacman -Qq pulseaudio &>/dev/null; then
        warn "PulseAudio is installed: the volume controls need pipewire-pulse in its place."
        continue
      fi
      keep+=("$p")
    done
    PKGS=("${keep[@]}")
  fi
  case $DISTRO in
    # Arch does not support installing without updating.
    arch) sudo pacman -Syu --needed --noconfirm "${PKGS[@]}" ;;
    fedora)
      sudo dnf -y install dnf-plugins-core
      sudo dnf -y copr enable errornointernet/quickshell
      sudo dnf -y --setopt=install_weak_deps=False install "${PKGS[@]}" ;;
    debian)
      sudo apt-get update
      if [[ ${VERSION_CODENAME:-} == trixie ]] && [[ $(apt-cache policy quickshell) != *Candidate:\ [0-9]* ]]; then
        printf 'Types: deb\nURIs: https://deb.debian.org/debian\nSuites: trixie-backports\nComponents: main\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n' |
          sudo tee /etc/apt/sources.list.d/dots-backports.sources >/dev/null
        sudo apt-get update
      fi
      sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${PKGS[@]}" ;;
  esac
}

fetch() { # fetch <name> <address> <tag or commit>
  local d="$CACHE/src/$1"
  [[ -d $d/.git ]] || git init -q "$d"
  git -C "$d" fetch -q --depth 1 "$2" "$3"
  git -C "$d" checkout -qf FETCH_HEAD
}

# Neither program is packaged by the three distributions.
lock_program() {
  # First, and even when the programs exist: without a rule no password would ever be accepted.
  if [[ ! -e /etc/pam.d/i3lock ]]; then
    if [[ $DISTRO == debian ]]; then echo '@include common-auth'; else echo 'auth include system-auth'; fi | sudo tee /etc/pam.d/i3lock >/dev/null
  fi
  if command -v i3lock-color >/dev/null && command -v betterlockscreen >/dev/null; then return; fi
  say "Building the lock screen"
  fetch i3lock-color https://github.com/Raymo111/i3lock-color 2.13.c.5
  fetch betterlockscreen https://github.com/betterlockscreen/betterlockscreen v4.4.0
  (cd "$CACHE/src/i3lock-color" && rm -rf build && autoreconf -fi && mkdir build && cd build && ../configure --prefix=/usr/local --sysconfdir=/etc && make -j"$(nproc)") >"$CACHE/lock.log" 2>&1 ||
    die "The lock screen could not be built, see $CACHE/lock.log"
  own() { # own <built file> <name>: lists what is ours, so uninstalling removes nothing else
    if command -v "$2" >/dev/null; then return; fi
    echo "/usr/local/bin/$2" | sudo tee -a /usr/local/share/dots-lock >/dev/null
    sudo install -Dm755 "$1" "/usr/local/bin/$2"
  }
  own "$CACHE/src/i3lock-color/build/i3lock" i3lock-color
  own "$CACHE/src/betterlockscreen/betterlockscreen" betterlockscreen
}

login_screen() {
  say "Installing the login screen (sudo)"
  local current prev=''
  sudo rm -rf "$THEME"
  sudo mkdir -p "$THEME" /etc/sddm.conf.d
  sudo cp "$REPO"/sddm/dots/* "$THEME/"
  sudo install -m644 "$LOCK" "$THEME/background.jpg"
  # The login screen cannot read fonts in your home folder.
  sudo install -Dm644 "$REPO/fonts/Outfit.ttf" /usr/local/share/fonts/dots/Outfit.ttf
  sudo fc-cache -f /usr/local/share/fonts/dots
  # Named to come after the file KDE writes.
  printf '[Theme]\nCurrent=dots\n' | sudo tee /etc/sddm.conf.d/zz-dots.conf >/dev/null
  current=$(readlink /etc/systemd/system/display-manager.service || true)
  if [[ $(basename "${current:-}") != sddm.service ]]; then
    if [[ -n $current ]]; then prev=$(basename "$current"); fi
    [[ -e $DATA/previous-login ]] || echo "$prev" >"$DATA/previous-login"
    set_login sddm.service
  fi
  if grep -qs '^Current=' /etc/sddm.conf; then warn "/etc/sddm.conf already chooses a theme and wins. Set Current=dots there."; fi
}

# ---------------------------------------------------------------- questions

# Yours first, then the one already installed, then the one that comes with the repository.
for f in "$REPO/pictures/wallpaper.jpg" "$DATA/wallpapers/jinx.jpg" "$REPO/local/wallpaper.jpg"; do
  if [[ -f $f ]]; then default_wallpaper=$f; fi
done
for f in "$REPO/pictures/lock.jpg" "$DATA/lock.jpg" "$REPO/local/lock.jpg"; do
  if [[ -f $f ]]; then default_lock=$f; fi
done
WALLPAPER=${WALLPAPER:-$default_wallpaper} LOCK=${LOCK:-$default_lock}

say "Openbox desktop for $PRETTY_NAME"
if ((PACKAGES)); then
  echo "System packages: ${PKGS[*]}"
  if [[ $DISTRO == arch ]]; then echo "This also updates your system, as Arch requires."; fi
  if [[ $DISTRO == fedora ]]; then echo "Adds the COPR repository errornointernet/quickshell."; fi
  if [[ $DISTRO == debian ]]; then echo "Adds Debian's own trixie-backports when Quickshell needs it."; fi
fi
echo "Your current Openbox, picom, kitty and GTK settings are copied to $BACKUP first."
ask "Continue?" || exit 1
if [[ $LOGIN == ask ]]; then
  if ask "Also use the matching login screen (SDDM) at startup?"; then LOGIN=yes; else LOGIN=no; fi
fi

if ((PACKAGES)); then say "Installing packages (sudo)"; packages; fi
for c in openbox picom kitty feh cargo git; do command -v $c >/dev/null || die "$c is missing"; done
cargo --version >/dev/null || die "Rust has no toolchain yet: rustup default stable"
command -v qs >/dev/null || die "Quickshell is missing"
version=$(qs --version | grep -oE '[0-9]+\.[0-9]+' | head -n1)
[[ $(printf '0.3\n%s\n' "$version" | sort -V | head -n1) == 0.3 ]] || die "Quickshell $version is too old, 0.3 is needed."

mkdir -p "$DATA" "$CACHE/src"
if ((PACKAGES)); then lock_program; fi

# ---------------------------------------------------------------- program

say "Building the background program"
CARGO_TARGET_DIR="$CACHE/target" cargo build --release --locked --quiet --manifest-path "$REPO/dots/Cargo.toml"
track "$HOME/.local/bin/dots"
install -Dm755 "$CACHE/target/release/dots" "$HOME/.local/bin/dots"

say "Installing the Mignon icons"
fetch mignon https://github.com/igorfmoraes/Mignon-icon-theme 1200971e8501caaeea8a4ec0c60f391765d712ab
for v in '' -light -dark; do track "$HOME/.local/share/icons/Mignon-pastel$v"; done
bash "$CACHE/src/mignon/install.sh" --all <<<n >"$CACHE/icons.log" 2>&1 || die "The icons could not be installed, see $CACHE/icons.log"

# ---------------------------------------------------------------- files

say "Copying the settings"
track "$HOME/.local/share/fonts/Outfit.ttf"
install -Dm644 "$REPO/fonts/Outfit.ttf" "$HOME/.local/share/fonts/Outfit.ttf"
fc-cache -f "$HOME/.local/share/fonts"
for f in rc.xml menu.xml autostart environment; do put "$REPO/config/openbox/$f" "$CONFIG/openbox/$f"; done
put "$REPO/config/picom/picom.conf" "$CONFIG/picom/picom.conf"
put "$REPO/config/kitty/kitty.conf" "$CONFIG/kitty/kitty.conf"
for f in dots-settings dots-wallpapers; do put "$REPO/config/applications/$f.desktop" "$HOME/.local/share/applications/$f.desktop"; done
rm -rf "$DATA/shell"
cp -r "$REPO/shell" "$DATA/shell"
cp "$REPO/config/prompt.sh" "$DATA/prompt.sh"
mkdir -p "$DATA/wallpapers"
cp -n "$REPO"/wallpapers/*.jpg "$DATA/wallpapers/" || true
if [[ ! $WALLPAPER -ef $DATA/wallpapers/jinx.jpg ]]; then install -m644 "$WALLPAPER" "$DATA/wallpapers/jinx.jpg"; fi
if [[ ! $LOCK -ef $DATA/lock.jpg ]]; then install -m644 "$LOCK" "$DATA/lock.jpg"; fi

# Written by the program at each theme change
for f in "$HOME/.themes/Dots" "$CONFIG"/gtk-{3,4}.0/{dots.css,settings.ini} "$CONFIG/kitty/dots.conf" \
  "$CONFIG"/{Vencord,vesktop}/themes/dots.css "$CONFIG/spicetify/Themes/Dots"; do
  track "$f"
  # A link would let the program change the file it points to, which has no backup.
  if [[ -L $f && -f $f ]]; then cp --remove-destination "$(realpath "$f")" "$f"; fi
done
line first "$CONFIG/gtk-3.0/gtk.css" "$GTK_LINE"
line first "$CONFIG/gtk-4.0/gtk.css" "$GTK_LINE"
for f in "$HOME/.bashrc" "$HOME/.zshrc"; do
  if [[ -f $f ]]; then line last "$f" "$SHELL_LINE"; fi
done
if [[ ! -e $DATA/previous-look ]] && command -v gsettings >/dev/null; then
  for k in color-scheme icon-theme; do
    v=$(gsettings get org.gnome.desktop.interface $k 2>/dev/null) && echo "$k $v" >>"$DATA/previous-look" || true
  done
fi
"$HOME/.local/bin/dots" apply || warn "Some theme files were not written (see above)."

if [[ $LOGIN == yes ]]; then login_screen; fi

# ---------------------------------------------------------------- end

say "Done. Log out and choose the Openbox session."
echo "Super+H opens the settings, Super+Space the applications, Super+A closes a window."
echo "Your own pictures: ./install.sh --wallpaper FILE --lock FILE"
if ! systemctl is-active -q NetworkManager 2>/dev/null; then warn "NetworkManager is not running: the Wi-Fi page stays empty until you enable it (sudo systemctl enable --now NetworkManager)."; fi
if ! systemctl is-active -q bluetooth 2>/dev/null; then warn "Bluetooth is off: sudo systemctl enable --now bluetooth"; fi
echo "To undo everything: ./install.sh --uninstall"
