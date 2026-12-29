Name:           gpu-power-profiles
Version:        1.0.1
Release:        1%{?dist}
Summary:        Switch the NVIDIA GPU of hybrid laptops from the power profiles
License:        GPL-3.0-or-later
URL:            https://github.com/aiViera/gpu-power-profiles
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz
BuildArch:      noarch

BuildRequires:  make
BuildRequires:  systemd-rpm-macros
Requires:       tuned-ppd
Requires:       psmisc
Requires:       util-linux
Requires:       libnotify
Requires:       /usr/bin/gtk-launch
Requires:       /usr/bin/gdbus
Recommends:     gnome-shell

%description
Power saver turns the NVIDIA GPU fully off (removed from the PCI bus, so the
firmware can cut its power), balanced keeps it available on demand and
performance makes it the default GPU. Apps holding the GPU are restarted
automatically, minimized if they were minimized (GNOME Shell extension).
No reboot and no BIOS changes needed.

%prep
%autosetup

%install
%make_install PREFIX=%{_prefix}

%post
%systemd_post gpu-power-profiles@.service
# First install: hook into tuned-ppd. Upgrades keep the existing setup.
[ "$1" -eq 1 ] && %{_bindir}/gpu-mode setup >/dev/null 2>&1 || :

%preun
[ "$1" -eq 0 ] && %{_bindir}/gpu-mode remove >/dev/null 2>&1 || :

%files
%license LICENSE
%doc README.md
%{_bindir}/gpu-mode
%{_bindir}/gpu-run
%{_unitdir}/gpu-power-profiles@.service
%{_prefix}/lib/environment.d/90-gpu-power-profiles.conf
%config(noreplace) %{_sysconfdir}/gpu-power-profiles.conf
%{_datadir}/gnome-shell/extensions/gpu-power-profiles@aiviera.github.io/
%ghost %dir %{_sharedstatedir}/gpu-power-profiles

%changelog
* Mon Dec 28 2026 aiViera - 1.0.1-1
- Unload nouveau before turning the NVIDIA back on if its driver is available
- Do not close any app while something that cannot be restarted holds the GPU
- Reopen apps started from custom keyboard shortcuts
- Say that a restart is needed when the desktop itself holds the GPU

* Sat Dec 05 2026 aiViera - 1.0.0-1
- First release
