# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# The hardware and boot settings from alarm-aurora's aurora-system-fixes 1-34, plus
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
#   63-aurora-wake-usb-hid         USB mice, trackpads and keyboards wake the Mac
#   66-aurora-ddc-i2c              the session's access to external displays' DDC
#                                  buses (ddcutil, PowerDevil brightness)
#   90-aurora-mount-ratelimit,     no 1 s early-boot stalls on systemd's mount
#   50-aurora-eager-mount          rate limit and the binfmt_misc automount
#   90-aurora-shutdown-timeouts    15 s (system) and 10 s (user) stop timeouts
#   zram-generator.conf            compressed swap in RAM, sized as on Fedora (all
#                                  of RAM, at most 8 GiB), from the lowest-priority
#                                  path so /etc/systemd/zram-generator.conf wins
# Its desktop-specific drop-ins (GNOME, malcontent, drkonqi, oomd, Wake for
# network) and aurora-install-keys, which remakes keys baked into Aurora's
# images, are left out.
#
# PV: alarm-aurora's pkgver 1, _p its pkgrel.

ALARM_COMMIT="70498a3386a15dd04747a85aa72237ff85657368"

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
	sys-apps/zram-generator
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
	doins 90-aurora-reboot-watchdog.conf 90-aurora-mount-ratelimit.conf \
		90-aurora-shutdown-timeouts.conf
	insinto /usr/lib/systemd/user.conf.d
	newins 90-aurora-user-shutdown-timeouts.conf 90-aurora-shutdown-timeouts.conf
	insinto /usr/lib/systemd/system/systemd-binfmt.service.d
	newins binfmt-eager-mount.conf 50-aurora-eager-mount.conf
	insinto /usr/lib/systemd
	doins zram-generator.conf

	udev_dorules 63-aurora-wake-usb-hid.rules 64-aurora-trackpad-clicks.rules \
		66-aurora-ddc-i2c.rules 70-aurora-accel.rules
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

	local v
	for v in ${REPLACING_VERSIONS:-0}; do
		if ver_test "${v}" -lt 1_p34; then
			elog "zram swap starts at the next boot. An empty"
			elog "  /etc/systemd/zram-generator.conf"
			elog "turns it off."
			break
		fi
	done
}

pkg_postrm() {
	udev_reload
}
