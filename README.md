# gpu-power-profiles

**Turn the NVIDIA GPU of a hybrid laptop fully off from the power menu — no reboot, no BIOS.**

On many Optimus laptops the NVIDIA GPU never really sleeps (no RTD3 runtime power
management), so it keeps draining the battery even when nothing uses it. Switching
it off usually means a BIOS option or a reboot. With `gpu-power-profiles` the GPU
simply follows the power profile you already pick in GNOME / KDE:

| Power profile | GPU mode | What happens |
|---|---|---|
| Power saver | `intel`  | NVIDIA removed from the PCI bus: the firmware can cut its power rail (0 W). Apps run on the integrated GPU. |
| Balanced    | `hybrid` | Integrated GPU by default, NVIDIA available on demand (`gpu-run`, Vulkan games). |
| Performance | `nvidia` | NVIDIA is the default GPU for newly started apps. |

When you switch to *Power saver* while some apps still hold the NVIDIA (a browser,
a chat app, a GNOME helper…), they are **closed and reopened automatically** on the
integrated GPU — minimized if they were minimized. Games and launchers (Steam,
Lutris, Wine…) are never closed: you get a notification and the GPU turns off when
you quit them.

## Requirements

- Fedora 41 or newer (or any distro with **tuned-ppd**, systemd and the proprietary NVIDIA driver)
- A laptop with an integrated GPU + NVIDIA GPU
- Desktop: **GNOME** is tested. **KDE Plasma** and other desktops should work (the
  power menu uses the same tuned-ppd service) but are not tested yet, and restarted
  apps come back as normal windows instead of minimized. A KWin script for KDE is
  planned for 1.1 — reports from KDE users are very welcome.

## Install

```sh
git clone https://github.com/aiViera/gpu-power-profiles
cd gpu-power-profiles
./install.sh
```

Log out and back in once. Then just change the power profile.

Uninstall with `./install.sh --uninstall`.

## Usage

```sh
gpu-mode status            # current mode, whether the NVIDIA is on, its power rail, who uses it
gpu-run blender            # run one app on the NVIDIA (balanced or performance)
gpu-run --auto %command%   # Steam/Lutris prefix: NVIDIA only in the performance profile
```

Example:

```
$ gpu-mode status
mode:     intel
NVIDIA:   off (removed from the PCI bus)
power:    cut (0 W)
```

Options live in `/etc/gpu-power-profiles.conf` (disable app restarts, change the list
of apps that are never closed).

## How it works

- **Profiles.** `gpu-mode setup` creates one tuned profile per entry of
  `/etc/tuned/ppd.conf` (e.g. `gpu-powersave` includes `powersave`) and points
  ppd.conf at them, so your existing tuning is kept. Each profile starts
  `gpu-power-profiles@<mode>.service`.
- **Default GPU.** A file in `environment.d` points `__EGL_VENDOR_LIBRARY_DIRS` and
  `VK_DRIVER_FILES` at `/var/lib/gpu-power-profiles/{egl,vulkan}`; each mode fills those
  folders with links to the allowed OpenGL/Vulkan drivers.
- **Power off.** In power saver the service waits until no process holds the GPU,
  restarting the apps it safely can, then removes every PCI function of the card.
  The PCIe port then suspends and, on laptops that expose it, the ACPI power
  resource of the GPU is switched off (`gpu-mode status` shows it). Leaving power
  saver rescans the bus.
- **Minimized apps.** On Wayland a root service cannot see windows, so a small GNOME
  Shell extension tells it which apps are minimized and minimizes them again when
  they are reopened.

## Troubleshooting

- `journalctl -t gpu-mode` shows every switch and which apps were restarted.
- If suspend fails with the NVIDIA driver on Fedora, check SELinux denials for
  `nvidia-sleep.sh` (`sudo ausearch -m avc -ts recent`).

## License

GPL-3.0-or-later
