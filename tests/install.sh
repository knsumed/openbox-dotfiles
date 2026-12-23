#!/usr/bin/env bash
# Installs, updates and uninstalls for a throwaway user. Run as root in a fresh container only:
#   docker run --rm -v "$PWD:/repo:ro" archlinux:latest bash /repo/tests/install.sh
set -uo pipefail
[[ -e /.dockerenv || -e /run/.containerenv ]] || { echo "Only inside a container"; exit 1; }
if command -v pacman >/dev/null; then pacman -Syu --noconfirm --needed sudo >/dev/null
elif command -v dnf >/dev/null; then dnf -yq install sudo >/dev/null
else apt-get -qq update && apt-get -qqy install sudo >/dev/null 2>&1; fi
useradd -m tester
echo 'Defaults env_keep += "HTTPS_PROXY HTTP_PROXY https_proxy http_proxy"
tester ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/tester

cat >/tmp/as-user.sh <<'T'
failed=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; failed=1; fi; }
cd ~
mkdir -p .config/openbox .config/gtk-3.0 .config/kitty "my files"
echo mine >.config/openbox/rc.xml
echo 'font_size 9' >"my files/kitty.conf"
ln -s "$HOME/my files/kitty.conf" .config/kitty/kitty.conf
printf '[Settings]\ngtk-theme-name=Old\ngtk-cursor-theme-name=Mine\n' >.config/gtk-3.0/settings.ini
printf 'window { color: red; }' >.config/gtk-3.0/gtk.css
printf 'alias a=b' >.bashrc
rm -f .bash_logout .bash_profile .profile
state() { find .config .bashrc "my files" .themes .local/bin .local/share/icons .local/share/applications -type f -o -type l 2>/dev/null | sort | while read -r f; do echo "$f $(readlink "$f") $(sha256sum <"$f")"; done; }
state >/tmp/before

/repo/install.sh --yes --login "$@" >/tmp/install1.log 2>&1
ok "install succeeds" "[[ $? == 0 ]]"
[[ $failed == 0 ]] || { tail -40 /tmp/install1.log; exit 1; }
export PATH="$HOME/.local/bin:$PATH"
ok "program runs" 'dots | grep -q daemon'
ok "Quickshell runs" 'qs --version | grep -q "0\.[3-9]"'
ok "lock screen runs" 'i3lock-color --version 2>&1 | grep -q "2.13.c.5" && [[ -e /etc/pam.d/i3lock ]]'
ok "icons" '[[ -e .local/share/icons/Mignon-pastel-dark/index.theme && -e .local/share/icons/Mignon-pastel-light/index.theme ]]'
ok "fonts" 'fc-list | grep -qi outfit && fc-list | grep -qi "jetbrains"'
ok "theme files" 'grep -q "" .themes/Dots/openbox-3/themerc .config/gtk-3.0/dots.css .config/kitty/dots.conf'
ok "GTK keeps other settings" 'grep -q "gtk-cursor-theme-name=Mine" .config/gtk-3.0/settings.ini && grep -q "color: red" .config/gtk-3.0/gtk.css'
ok "the import comes first" 'head -n1 .config/gtk-3.0/gtk.css | grep -q dots.css'
ok "linked file is not written through" 'grep -qx "font_size 9" "my files/kitty.conf" && [[ ! -L .config/kitty/kitty.conf ]]'
ok "bash still starts" 'bash -ic "alias a; alias fetch" 2>/dev/null | grep -c alias | grep -qx 2'
ok "login theme" '[[ -e /usr/share/sddm/themes/dots/Main.qml ]] && grep -q dots /etc/sddm.conf.d/dots.conf && readlink /etc/systemd/system/display-manager.service | grep -q sddm'
ok "shell files" '[[ -e .local/share/dots/shell/shell.qml ]]'

echo '<!-- edited -->' >>.config/openbox/rc.xml
echo 'alias later=yes' >>.bashrc
/repo/install.sh --yes --login --no-packages >/tmp/install2.log 2>&1
ok "update succeeds" "[[ $? == 0 ]]"
ok "one shell line only" '[[ $(grep -c "added by dots" .bashrc) == 1 && $(grep -c dots.css .config/gtk-3.0/gtk.css) == 1 ]]'
ok "edits are kept in a dated copy" 'grep -rq "<!-- edited -->" .local/share/dots/backup/2*'
ok "first backup is untouched" 'grep -qx mine ".local/share/dots/backup/original$HOME/.config/openbox/rc.xml"'

/repo/install.sh --uninstall --yes >/tmp/uninstall.log 2>&1
ok "uninstall succeeds" "[[ $? == 0 ]]"
ok "later additions survive" 'grep -q "alias later=yes" .bashrc'
sed -i '/alias later/d' .bashrc
# A final line break is the only thing added to a file that had none.
[[ $(<.bashrc) == 'alias a=b' ]] && printf 'alias a=b' >.bashrc
state >/tmp/after
ok "every file is back" 'diff /tmp/before /tmp/after'
ok "login theme removed" '[[ ! -e /usr/share/sddm/themes/dots && ! -e /etc/sddm.conf.d/dots.conf && ! -e /usr/local/bin/i3lock-color ]]'
[[ $failed == 0 ]] || tail -n 15 /tmp/install2.log /tmp/uninstall.log
exit $failed
T
sudo -iu tester env ${HTTPS_PROXY:+HTTPS_PROXY="$HTTPS_PROXY" https_proxy="$HTTPS_PROXY"} bash /tmp/as-user.sh
