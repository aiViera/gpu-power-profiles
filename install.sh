#!/bin/bash
# Install or remove gpu-power-profiles from this folder.
#   ./install.sh              install and set up
#   ./install.sh --uninstall  undo everything
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
UUID=gpu-power-profiles@aiviera.github.io

say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || die "run it as your user, not as root (it asks for sudo when needed)"

# Turn the GNOME Shell extension on or off for the current user (if GNOME is used).
extension() {
    command -v gsettings >/dev/null && gsettings list-schemas | grep -qx org.gnome.shell || return 0
    python3 - "$1" "$UUID" <<'PY'
import ast, subprocess, sys
action, uuid = sys.argv[1:]
key = ['org.gnome.shell', 'enabled-extensions']
cur = ast.literal_eval(subprocess.check_output(['gsettings', 'get', *key], text=True).removeprefix('@as '))
new = [e for e in cur if e != uuid] + ([uuid] if action == 'enable' else [])
subprocess.run(['gsettings', 'set', *key, str(new)], check=True)
PY
}

if [[ ${1:-} == --uninstall ]]; then
    sudo gpu-mode remove || true
    sudo make uninstall
    sudo systemctl daemon-reload
    extension disable
    say "gpu-power-profiles removed. Log out and back in."
    exit 0
fi

# The card is not on the bus while it is off (power saver): then gpu-mode knows it.
[[ -s /var/lib/gpu-power-profiles/gpu ]] || grep -qsx 0x10de /sys/bus/pci/devices/*/vendor \
    || die "no NVIDIA GPU found"
modinfo -F version nvidia &>/dev/null || die "the NVIDIA driver is not loaded (install akmod-nvidia from RPM Fusion)"
if [[ ! -f /etc/tuned/ppd.conf ]]; then
    say "Installing tuned-ppd (power profiles backend)…"
    sudo dnf install -y tuned-ppd
fi

say "Installing…"
sudo make install
sudo systemctl daemon-reload
sudo gpu-mode setup
extension enable
# The systemd user manager outlives a logout, so a relogin alone would keep the old
# environment: push the new default-GPU variables into the running session now.
env_vars=(__EGL_VENDOR_LIBRARY_DIRS=/var/lib/gpu-power-profiles/egl
          VK_DRIVER_FILES=/var/lib/gpu-power-profiles/vulkan)
systemctl --user set-environment "${env_vars[@]}" 2>/dev/null || true
dbus-update-activation-environment --systemd "${env_vars[@]}" 2>/dev/null || true
# A global GPU-forcing variable left by another setup (e.g. __NV_PRIME_RENDER_OFFLOAD=1)
# would make every app load the NVIDIA driver: warn, since the session keeps re-exporting it.
if leftover=$(systemctl --user show-environment 2>/dev/null \
        | grep -oE '^(__NV_PRIME_RENDER_OFFLOAD|__GLX_VENDOR_LIBRARY_NAME|__VK_LAYER_NV_optimus|DRI_PRIME)=' \
        | tr -d = | paste -sd' '); [[ -n $leftover ]]; then
    say "Warning: your session sets $leftover globally (left by another GPU setup)."
    say "Remove it from environment.d / your profile and reboot, or every app will load the NVIDIA driver."
fi
say "Done. Reboot (or log out and back in) once; then just change the power profile."
