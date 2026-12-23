# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's Secure Enclave integration, from alarm-aurora at ALARM_COMMIT:
#
# - packages/aurora-sep (pkgver 1, pkgrel 34; PV is 1_p34): the loader that
#   brings up the apple_sep module once /var is mounted, Touch ID readiness,
#   the calibration setup (aurora-touchid-setup, extract-mesa-calibration),
#   the fprintd, logind, sleep and suspend drop-ins, touchid-pam, and the
#   SEP OS identity mirror that aura Stage 2 reads from the ESP;
# - packages/aurora-sep-host-state (always: Arch's aurora-sep requires it),
#   packages/aurora-sep-luks (USE=luks) and packages/aurora-sep-sk (USE=sk),
#   built from aurora-sep-userspace at SEP_COMMIT (sources.json pin).
#
# Differences from Arch:
# - Arch's pacman hooks edit sudo's and system-auth's PAM stacks
#   (touchid-pam) and system-auth's password stack (sep-fde-pam) on every
#   install. Here both scripts are installed and run by the administrator;
#   pkg_postinst explains how. The removal step runs in pkg_prerm, as Arch's
#   pre_remove does, and touches only what the scripts recorded adding.
# - USE=luks installs the dracut module instead of the mkinitcpio hook.
# - The sep-key group comes from the sysusers.d file at pkg_postinst.
# - aurora-xart provides `aurora-xart reset-touchid`, which the loader names
#   as the way to start Touch ID over.

ALARM_COMMIT="be012da2ee6d1a734b73100db87d07a0ed69a33e"
SEP_COMMIT="9f762250c4edd43a7193955bfad346a1268cf93a"

PYTHON_COMPAT=( python3_{12..14} )

inherit linux-info optfeature pam python-single-r1 systemd toolchain-funcs udev

DESCRIPTION="Apple Secure Enclave trusted keys and Touch ID integration for Aurora"
HOMEPAGE="
	https://github.com/aurora-silicon/alarm-aurora
	https://github.com/aurora-silicon/aurora-sep-userspace
"
SRC_URI="
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/aurora-sep-userspace/archive/${SEP_COMMIT}.tar.gz
		-> aurora-sep-userspace-${SEP_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-sep-userspace-${SEP_COMMIT}"

LICENSE="GPL-2 MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="luks sk test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

DEPEND="
	luks? (
		dev-libs/json-c:=
		sys-fs/cryptsetup:=[-static]
		sys-libs/pam
	)
	sk? ( dev-libs/openssl:= )
"
RDEPEND="
	${DEPEND}
	${PYTHON_DEPS}
	>=sys-auth/fprintd-1.94.5-r100
	>=sys-auth/libfprint-1.94.100
	sys-apps/aurora-touchid-rearm
	sys-apps/aurora-xart
	sys-apps/coreutils
	sys-apps/gawk
	sys-apps/grep
	sys-apps/keyutils
	sys-apps/kmod
	sys-apps/systemd
	sys-apps/util-linux
	luks? ( sys-kernel/dracut )
	sk? (
		dev-libs/libfido2
		net-misc/openssh[security-key]
	)
"
BDEPEND="
	virtual/pkgconfig
	test? ( ${PYTHON_DEPS} )
"

ALARM="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages"

pkg_setup() {
	# apple_sep must be a module (=m): the units skip a built-in driver.
	CONFIG_CHECK="~APPLE_SEP ~KEYS ~TRUSTED_KEYS"
	use luks && CONFIG_CHECK+=" ~CRYPTO_USER_API_AEAD ~CRYPTO_CCM"
	linux-info_pkg_setup
	python-single-r1_pkg_setup
}

src_compile() {
	emake -C host-state LIBEXECDIR=/usr/libexec
	# The Makefiles append their own flags to CFLAGS from the environment.
	if use luks; then
		emake -C luks CC="$(tc-getCC)" PKG_CONFIG="$(tc-getPKG_CONFIG)" \
			PAMDIR="$(getpam_mod_dir)"
	fi
	if use sk; then
		emake -C sk CC="$(tc-getCC)" PKG_CONFIG="$(tc-getPKG_CONFIG)"
	fi
}

src_test() {
	emake -C host-state check PYTHON="${EPYTHON}"
	# The luks and sk suites need the kernel keyring, AF_ALG, root or
	# OpenSSH's sk helper; Arch runs only parts of them. They run in
	# aurora-sep-userspace's CI.
}

src_install() {
	local sep="${ALARM}/aurora-sep" name

	# aurora-sep (alarm-aurora's package(), unchanged paths)
	exeinto /usr/libexec
	newexe "${sep}/load-driver" aurora-sep-load
	doexe "${sep}"/{aurora-sep-ready,aurora-sep-greeter-fingerprint,aurora-sep-identity-mirror}
	newexe "${sep}/sensor-present" aurora-sep-sensor-present
	exeinto /usr/libexec/aurora
	doexe "${sep}"/{extract-mesa-calibration,touchid-setup-needed,touchid-pam}
	dobin "${sep}"/{aurora-sep,aurora-touchid-setup}

	for name in aurora-sep.service aurora-sep-ready.service aurora-sep.timer \
		aurora-sep-greeter-fingerprint.service aurora-touchid-setup.service \
		aurora-sep-identity-mirror.service; do
		sed -e 's|/usr/local/sbin/|/usr/libexec/|g' \
			-e 's|^ExecStart=/usr/sbin/|ExecStart=/usr/bin/|' \
			"${sep}/${name}" > "${T}/${name}" || die
		systemd_dounit "${T}/${name}"
	done

	insinto /usr/lib/modprobe.d
	doins "${sep}/aurora-sep-load.conf"

	insinto /usr/lib/systemd/system/fprintd.service.d
	newins "${sep}/fprintd-aurora.conf" aurora-sep.conf
	sed 's|@FPRINTD@|/usr/libexec/fprintd|' "${sep}/fprintd-no-timeout.conf.in" \
		> "${T}/50-aurora-sep-no-timeout.conf" || die
	doins "${T}/50-aurora-sep-no-timeout.conf"

	# The greeter unit is not listed, so it stays off until enabled.
	insinto /usr/lib/systemd/system-preset
	newins - 80-aurora-sep.preset <<< "enable aurora-sep.timer"

	dodoc "${sep}"/{README.md,XART-SAFETY.md,OS-IDENTITY.md}
	docompress -x "/usr/share/doc/${PF}"

	# Early safe default; later distribution/admin power-button policy wins.
	insinto /usr/lib/systemd/logind.conf.d
	newins "${sep}/logind-aurora-sep.conf" 05-aurora-sep.conf
	insinto /usr/lib/systemd/sleep.conf.d
	doins "${sep}/20-aurora-suspend.conf"
	# Ordering only: never start a disabled loader or retry a failed load.
	for name in systemd-suspend systemd-hybrid-sleep systemd-suspend-then-hibernate; do
		insinto "/usr/lib/systemd/system/${name}.service.d"
		newins "${sep}/sleep-aurora-sep.conf" aurora-sep.conf
	done
	insinto /etc/xdg
	doins "${sep}/powerdevilrc"

	# aurora-sep-host-state
	emake -C host-state DESTDIR="${D}" PREFIX=/usr LIBEXECDIR=/usr/libexec \
		UNITDIR="$(systemd_get_systemunitdir)" \
		PRESETDIR=/usr/lib/systemd/system-preset \
		DOCDIR="/usr/share/doc/${PF}/host-state" install

	python_fix_shebang "${ED}"/usr/bin "${ED}"/usr/libexec

	if use luks; then
		# Nothing is enrolled by installing: aurora-sep-cryptenroll and
		# aurora-sep-fde are run per volume.
		emake -C luks DESTDIR="${D}" PREFIX=/usr \
			PKG_CONFIG="$(tc-getPKG_CONFIG)" \
			TOKENDIR="/usr/$(get_libdir)/cryptsetup" LIBEXECDIR=/usr/libexec \
			PAMDIR="$(getpam_mod_dir)" SYSCONFDIR=/etc \
			UNITDIR="$(systemd_get_systemunitdir)" install install-dracut
		exeinto /usr/libexec/aurora
		doexe "${ALARM}/aurora-sep-luks/sep-fde-pam"
		dodoc docs/{luks-sep.md,luks-sep-initrd.md,luks-sep-owners.md}
	fi

	if use sk; then
		emake -C sk DESTDIR="${D}" PREFIX=/usr LIBDIR="/usr/$(get_libdir)" \
			PKG_CONFIG="$(tc-getPKG_CONFIG)" \
			UDEVRULESDIR="$(get_udevdir)/rules.d" \
			SYSUSERSDIR=/usr/lib/sysusers.d install
		dodoc docs/ssh-sk.md
	fi
}

pkg_postinst() {
	if use sk; then
		systemd-sysusers --root="${ROOT:-/}" aurora-sep-key.conf ||
			ewarn "Create the sep-key group: systemd-sysusers aurora-sep-key.conf"
		udev_reload
	fi

	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-sep.timer aurora-sep-host-state-repair.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-sep.timer and aurora-sep-host-state-repair.service"
	fi

	# As Arch's post_install and post_upgrade: bring aura Stage 2's copy of
	# the SEP OS identity up to date before the next update-aura run, on a
	# running system whose enclave driver is loaded.
	local diag
	if [[ -z ${ROOT} && -d /run/systemd/system ]]; then
		for diag in /sys/bus/platform/devices/*.sep/diag/os_identity; do
			[[ -f ${diag} ]] || continue
			{ systemctl daemon-reload &&
				systemctl start aurora-sep-identity-mirror.service ; } ||
				ewarn "aurora-sep-identity-mirror.service failed; see its journal"
			break
		done
	fi

	elog "Touch ID needs this Mac's sensor calibration; aurora-touchid-setup.service"
	elog "builds it at boot (extract-mesa-calibration reads the Touch ID sensor's"
	elog "\"Mesa\" factory data; it has nothing to do with Mesa 3D). See"
	elog "/usr/share/doc/${PF}/README.md, and read"
	elog "XART-SAFETY.md and OS-IDENTITY.md before enrolling a fingerprint."
	elog
	elog "To offer Touch ID to sudo (a fingerprint, or else the password) and let a"
	elog "password re-arm a Touch ID lockout, run once as root:"
	elog "  /usr/libexec/aurora/touchid-pam"
	elog "It adds '-auth sufficient pam_fprintd.so' in front of /etc/pam.d/sudo's auth"
	elog "lines and '-auth optional pam_aurora_touchid.so' after system-auth's last"
	elog "auth line, records what it added in /var/lib/aurora-sep, and leaves a line"
	elog "you later remove alone. Neither line can lock you out: without fprintd, a"
	elog "reader or the module, PAM skips them and asks for the password. Re-run it"
	elog "after accepting a new sudo or pambase file with etc-update/dispatch-conf."
	elog "Gentoo's polkit ships /etc/pam.d/polkit-1 itself, which touchid-pam leaves"
	elog "alone; add the pam_fprintd line there by hand if you want it."
	if use luks; then
		elog
		elog "To have password changes also change the disk password of Secure Enclave"
		elog "volumes (aurora-sep-fde), run /usr/libexec/aurora/sep-fde-pam once. It"
		elog "only edits a system-auth with exactly one 'password required pam_unix.so'"
		elog "line. After enrolling a volume the initramfs opens, rebuild it (dracut -f)."
	fi

	optfeature "fingerprint at the GNOME login screen (aurora-sep-greeter-fingerprint.service)" \
		"dev-libs/glib[elf]"
}

pkg_prerm() {
	[[ -n ${REPLACED_BY_VERSION} ]] && return
	# Arch's pre_remove: undo only what the scripts recorded adding.
	local env=(
		AURORA_PAM_DIR="${EROOT}/etc/pam.d"
		AURORA_PAM_VENDOR_DIR="${EROOT}/usr/lib/pam.d"
		AURORA_SEP_STATE_DIR="${EROOT}/var/lib/aurora-sep"
	)
	env "${env[@]}" "${EROOT}/usr/libexec/aurora/touchid-pam" --remove || :
	if use luks; then
		env "${env[@]}" "${EROOT}/usr/libexec/aurora/sep-fde-pam" --remove || :
	fi
	systemctl --root="${ROOT:-/}" disable aurora-sep-host-state-repair.service \
		>/dev/null 2>&1 || :
}
