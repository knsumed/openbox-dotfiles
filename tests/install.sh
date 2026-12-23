#!/usr/bin/env bash
# Installs, updates and uninstalls for a throwaway user. Run as root in a fresh container only:
#   docker run --rm -v "$PWD:/repo:ro" archlinux:latest bash /repo/tests/install.sh
set -uo pipefail
[[ -e /.dockerenv || -e /run/.containerenv ]] || { echo "Only inside a container"; exit 1; }
if command -v pacman >/dev/null; then pacman -Syu --noconfirm --needed sudo >/dev/null
elif command -v dnf >/dev/null; then dnf -yq install sudo >/dev/null
else apt-get -qq update && apt-get -qqy install sudo >/dev/null 2>&1; fi
useradd -m tester
# A copy, because bash reads a script while it runs.
cp -r /repo /tmp/repo && rm -rf /tmp/repo/dots/target /tmp/repo/local && chmod -R a+rX /tmp/repo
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
printf '[Settings]\ngtk-theme-name=Old\ngtk-cursor-theme-name=Mine\n' >"my files/settings.ini"
ln -s "$HOME/my files/settings.ini" .config/gtk-3.0/settings.ini
printf 'window { color: red; }' >.config/gtk-3.0/gtk.css
printf 'alias a=b' >.bashrc
rm -f .bash_logout .bash_profile .profile
# glib keeps its own settings here when dconf is absent; checked separately.
state() { find .config .bashrc "my files" .themes .local/bin .local/share/icons .local/share/applications -type f -o -type l 2>/dev/null | grep -v glib-2.0 | sort | while read -r f; do echo "$f $(readlink "$f") $(sha256sum <"$f")"; done; }
state >/tmp/before

/tmp/repo/install.sh --yes --login "$@" >/tmp/install1.log 2>&1
ok "install succeeds" "[[ $? == 0 ]]"
[[ $failed == 0 ]] || { tail -40 /tmp/install1.log; exit 1; }
export PATH="$HOME/.local/bin:$PATH"
ok "program runs" 'dots | grep -q daemon'
ok "Quickshell runs" 'qs --version | grep -q "0\.[3-9]"'
ok "lock screen runs" 'i3lock-color --version 2>&1 | grep -q Raymond && [[ -e /etc/pam.d/i3lock ]]'
ok "icons" '[[ -e .local/share/icons/Mignon-pastel-dark/index.theme && -e .local/share/icons/Mignon-pastel-light/index.theme ]]'
ok "fonts" 'fc-list | grep -qi outfit && fc-list | grep -qi "jetbrains"'
ok "theme files" 'grep -q "" .themes/Dots/openbox-3/themerc .config/gtk-3.0/dots.css .config/kitty/dots.conf'
ok "GTK keeps other settings" 'grep -q "gtk-cursor-theme-name=Mine" .config/gtk-3.0/settings.ini && grep -q "color: red" .config/gtk-3.0/gtk.css'
ok "the import comes first" 'head -n1 .config/gtk-3.0/gtk.css | grep -q dots.css'
ok "linked file is not written through" 'grep -qx "font_size 9" "my files/kitty.conf" && [[ ! -L .config/kitty/kitty.conf ]]'
ok "bash still starts" 'bash -ic "alias a; alias fetch" 2>/dev/null | grep -c alias | grep -qx 2'
ok "login theme" '[[ -e /usr/share/sddm/themes/dots/Main.qml ]] && grep -q dots /etc/sddm.conf.d/zz-dots.conf && readlink /etc/systemd/system/display-manager.service | grep -q sddm'
ok "pictures" 'cmp -s /tmp/repo/pictures/wallpaper.jpg .local/share/dots/wallpapers/jinx.jpg && cmp -s /tmp/repo/pictures/lock.jpg .local/share/dots/lock.jpg && cmp -s /tmp/repo/pictures/lock.jpg /usr/share/sddm/themes/dots/background.jpg'
ok "shell files" '[[ -e .local/share/dots/shell/shell.qml ]]'

echo '<!-- edited -->' >>.config/openbox/rc.xml
echo 'alias later=yes' >>.bashrc
/tmp/repo/install.sh --yes --login --no-packages --wallpaper /tmp/repo/wallpapers/iris.jpg >/tmp/install2.log 2>&1
/tmp/repo/install.sh --yes --login --no-packages >/tmp/install2.log 2>&1
ok "update succeeds" "[[ $? == 0 ]]"
ok "an update keeps your picture" 'cmp -s /tmp/repo/wallpapers/iris.jpg .local/share/dots/wallpapers/jinx.jpg'
ok "one shell line only" '[[ $(grep -c "added by dots" .bashrc) == 1 && $(grep -c dots.css .config/gtk-3.0/gtk.css) == 1 ]]'
ok "edits are kept in a dated copy" 'grep -rq "<!-- edited -->" .local/share/dots/backup/2*'
ok "first backup is untouched" 'grep -qx mine ".local/share/dots/backup/original$HOME/.config/openbox/rc.xml"'

ok "an update keeps the shortcuts" 'grep -q "dots ui settings" .config/openbox/rc.xml'
sudo mv /etc/sudoers.d/tester /root/sudoers.tester
/tmp/repo/install.sh --uninstall --yes </dev/null >/tmp/uninstall0.log 2>&1
ok "a refused password stops the uninstall" "[[ $? != 0 ]]"
touch /tmp/need-sudo; while [[ -e /tmp/need-sudo ]]; do sleep .2; done
/tmp/repo/install.sh --uninstall --yes >/tmp/uninstall.log 2>&1
ok "uninstall succeeds" "[[ $? == 0 ]]"
ok "later additions survive" 'grep -q "alias later=yes" .bashrc'
sed -i '/alias later/d' .bashrc
# A final line break is the only thing added to a file that had none.
[[ $(<.bashrc) == 'alias a=b' ]] && printf 'alias a=b' >.bashrc
state >/tmp/after
ok "every file is back" 'diff /tmp/before /tmp/after'
ok "icon setting is back" '! gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | grep -q Mignon'
ok "login theme removed" '[[ ! -e /usr/share/sddm/themes/dots && ! -e /etc/sddm.conf.d/zz-dots.conf && ! -e /usr/local/bin/i3lock-color ]]'
[[ $failed == 0 ]] || tail -n 15 /tmp/install2.log /tmp/uninstall.log
exit $failed
T
cat >/tmp/unlock.sh <<'T'
SCREEN=$((RANDOM % 400 + 100)) # containers may share the host's displays
# The lock must open with the right password, and only with it.
echo tester:right1 | chpasswd
if command -v pacman >/dev/null; then pacman -S --noconfirm --needed xorg-server-xvfb xdotool >/dev/null
elif command -v dnf >/dev/null; then dnf -yq install xorg-x11-server-Xvfb xdotool >/dev/null
else apt-get -qqy install xvfb xdotool >/dev/null 2>&1; fi
Xvfb ":$SCREEN" -screen 0 1280x720x24 -ac >/dev/null 2>&1 &
sleep 2
export DISPLAY=:$SCREEN
sudo -iu tester env DISPLAY=:$SCREEN .local/bin/dots lock >/tmp/lock.log 2>&1 &
job=$!
sleep 2
xdotool type wrong; xdotool key Return; sleep 4
kill -0 $job 2>/dev/null && echo "ok   wrong password stays locked" || { echo "FAIL lock did not hold"; cat /tmp/lock.log; exit 1; }
xdotool type right1; xdotool key Return; sleep 3
kill -0 $job 2>/dev/null && { echo "FAIL right password refused"; exit 1; } || echo "ok   right password unlocks"
# Each distribution has its own Qt version, so the interface must load on all of them.
install -d -m700 -o tester /tmp/runtime-tester
sudo -iu tester env XDG_RUNTIME_DIR=/tmp/runtime-tester DISPLAY=:$SCREEN QT_QPA_PLATFORM=xcb LANG=C.UTF-8 timeout 8 .local/bin/dots shell >/tmp/shell.log 2>&1
grep -q "Configuration Loaded" /tmp/shell.log && ! grep -q "is not a type\|Failed to load\|ReferenceError\|TypeError" /tmp/shell.log && echo "ok   interface loads" || { echo "FAIL interface"; cat /tmp/shell.log; exit 1; }
T
sed -i 's#^echo .<!-- edited#sudo bash /tmp/unlock.sh || failed=1\n&#' /tmp/as-user.sh
(while sleep .2; do if [[ -e /tmp/need-sudo ]]; then mv /root/sudoers.tester /etc/sudoers.d/tester; rm /tmp/need-sudo; fi; done) &
sudo -iu tester env ${HTTPS_PROXY:+HTTPS_PROXY="$HTTPS_PROXY" https_proxy="$HTTPS_PROXY"} bash /tmp/as-user.sh
