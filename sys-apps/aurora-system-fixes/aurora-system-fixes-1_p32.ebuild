# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# The hardware settings from alarm-aurora's aurora-system-fixes 1-21, plus
# Bluetooth enabled by preset, as Aurora's images enable it:
#   aurora-power-defaults.service  PCIe ASPM L1 substates and no realtime
#                                  utilization floor (sched_util_clamp_min_rt_default=0)
#   85-aurora-brcmfmac-powersave   802.11 power save on the Broadcom Wi-Fi
#   64-aurora-trackpad-clicks      clicks played by the host on haptic MTP trackpads
#   90-aurora-reboot-watchdog      reboot/kexec watchdog within the Apple
#                                  watchdog's ~178 s range
#   70-aurora-accel, accel group   the Neural Engine node for the accel group and
#                                  the seat user instead of mode 0666
#   99-aurora-mthp-2m              2 MiB contpte mTHP always, 32 MiB PMD THP only
#                                  on madvise, khugepaged max_ptes_none 256
# Its desktop-specific drop-ins (GNOME, malcontent, drkonqi, oomd, Wake for
# network) are left out.
#
# PV: alarm-aurora's pkgver 1, _p its pkgrel.

ALARM_COMMIT="262ab47f0cc5e0d9d40d1159b2cc2a973d2cd357"

inherit systemd tmpfiles udev

DESCRIPTION="Aurora's power, Wi-Fi, trackpad, watchdog and Neural Engine settings for Apple Silicon"
HOMEPAGE="https://github.com/aurora-silicon/alarm-aurora/tree/main/packages/aurora-system-fixes"
SRC_URI="
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages/aurora-system-fixes"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"

RDEPEND="
	net-wireless/bluez
	sys-apps/systemd
	sys-process/procps
"

src_install() {
	# Wanted by sysinit.target from the package, as on Arch, so it runs
	# without a preset; ConditionFirmware skips machines that are not Macs.
	systemd_dounit aurora-power-defaults.service
	dosym ../aurora-power-defaults.service \
		"$(systemd_get_systemunitdir)"/sysinit.target.wants/aurora-power-defaults.service

	insinto /usr/lib/NetworkManager/conf.d
	doins 85-aurora-brcmfmac-powersave.conf

	insinto /usr/lib/systemd/system.conf.d
	doins 90-aurora-reboot-watchdog.conf

	udev_dorules 64-aurora-trackpad-clicks.rules 70-aurora-accel.rules
	insinto /usr/lib/sysusers.d
	newins aurora-accel.sysusers aurora-accel.conf

	dotmpfiles 99-aurora-mthp-2m.conf

	insinto /usr/lib/systemd/system-preset
	newins - 90-aurora-system-fixes.preset <<-EOF
		enable bluetooth.service
	EOF
}

pkg_postinst() {
	udev_reload
	tmpfiles_process 99-aurora-mthp-2m.conf
	systemd-sysusers --root="${ROOT:-/}" aurora-accel.conf ||
		ewarn "Create the accel group: systemd-sysusers aurora-accel.conf"

	if [[ -z ${ROOT} ]] && ! systemd-detect-virt -q --chroot && [[ -S /run/udev/control ]]; then
		# A change event does not reapply GROUP and MODE; an add event does.
		udevadm trigger --action=add --subsystem-match=accel --settle || :
	fi

	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset bluetooth.service \
			>/dev/null 2>&1 || ewarn "Enable bluetooth.service"
		elog "The power defaults, trackpad clicks and reboot watchdog take effect"
		elog "at the next boot. To keep the kernel's power defaults:"
		elog "  systemctl mask aurora-power-defaults.service"
		elog "To keep the trackpad's own click, create an empty"
		elog "  /etc/udev/rules.d/64-aurora-trackpad-clicks.rules"
	fi
}

pkg_postrm() {
	udev_reload
}
