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

### Fedora (COPR)

```sh
sudo dnf copr enable stttivienyx/gpu-power-profiles
sudo dnf install gpu-power-profiles
```

Reboot once, then just change the power profile. Uninstall with
`sudo dnf remove gpu-power-profiles`.

### From source

```sh
git clone https://github.com/aiViera/gpu-power-profiles
cd gpu-power-profiles
./install.sh
```

Reboot once (logging out also works, but the systemd user manager can outlive the
logout and keep the old environment). Then just change the power profile.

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

## Updating the system

**Before a system update that brings a new kernel or NVIDIA driver, switch to
*Balanced* or *Performance*, and stay there until you have rebooted and the driver is
loaded.** Do not update and reboot in *Power saver*.

1. Pick *Balanced* and check that `gpu-mode status` shows the NVIDIA on.
2. Update and reboot. The first boot can take a few minutes while akmods builds the driver.
3. Check that `lspci -nnk -d 10de:` says `Kernel driver in use: nvidia`. Now you can go
   back to *Power saver*.

Why: on Fedora with the RPM Fusion driver (`akmod-nvidia`), the module for a new kernel
may be built during the first boot. The build itself does not need the card, but in
*Power saver* the card is removed from the bus meanwhile, so the `nvidia` module is not
loaded when the build ends and RPM Fusion's `nvidia-fallback.service` loads `nouveau`
instead. When you later leave *Power saver*, `nouveau` takes the card, the desktop
(`gnome-shell`) opens it, and it can no longer be turned off: `journalctl -t gpu-mode`
shows `waiting for: gnome-shell`.

If it already happened, reboot once more: the driver is built by then and `nvidia`
loads normally. Seen on Fedora 45 when updating to kernel 7.3.11.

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

## Appendix: Flatpak apps and the NVIDIA libraries

Measured on a Lenovo 83LK (RTX 4050, driver 620.73.04, Fedora, GNOME) with ZapZap
(`com.rtosta.zapzap`, Flatpak) in power saver:

| | Value |
|---|---|
| NVIDIA | off, removed from the PCI bus, power rail cut (`gpu-mode status`: 0 W) |
| ZapZap renders on | the integrated GPU (`/dev/dri/renderD128`, Intel) |
| NVIDIA libraries loaded in ZapZap | yes: `libEGL_nvidia`, `libnvidia-eglcore`, `libnvidia-glsi`… (~39 MB of RAM) |
| NVIDIA device files open | only `/dev/nvidiactl` (no GPU behind it) |
| Extra power | none measurable: there is no device to wake |

**Why.** Flatpak apps do not see the host's `/var/lib/gpu-power-profiles` folders,
so the default-GPU setting does not reach them. Inside the sandbox libglvnd reads the
vendor files of the `org.freedesktop.Platform.GL.nvidia-*` extension, where
`10_nvidia.json` comes before `50_mesa.json`: it loads the NVIDIA EGL library first,
finds no GPU and falls back to Mesa. This happens with or without
`__NV_PRIME_RENDER_OFFLOAD` (tested both ways).

**What it means.**
- *Power saver:* harmless. The card is gone, so nothing can power it up; the cost is
  ~39 MB of RAM per Flatpak app with a GPU-accelerated window. The `nvidia` kernel
  modules stay loaded while `/dev/nvidiactl` is open.
- *Balanced / performance:* such apps open the NVIDIA when they start. On the next
  switch to power saver they are restarted automatically (this is what the
  "closing … to release the NVIDIA" lines in `journalctl -t gpu-mode` are).
- A session-wide `__NV_PRIME_RENDER_OFFLOAD=1` (left by an older setup or a manual
  `environment.d` file) makes *every* app load the NVIDIA driver. `install.sh` warns
  about it, and apps restarted by `gpu-mode` never inherit these variables.

## License

GPL-3.0-or-later
