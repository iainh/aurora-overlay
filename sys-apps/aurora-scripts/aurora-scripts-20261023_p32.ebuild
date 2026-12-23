# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's boot integration for a dracut, GRUB and systemd system:
#
# - asahi-alarm's asahi-scripts tag (ESP lookup and the dracut modules that
#   load the Mac's vendor firmware from the ESP);
# - Aurora's trial-then-commit Stage 2 updater, alarm-aurora's update-aura
#   with fedora-aurora's bootchain.py and its Arch layout (bootchain_arch.py):
#   a dist-kernel installs /usr/lib/modules/<release>/{vmlinuz,dtbs,dtb-abi}
#   as Arch's linux-aurora does. bootchain_arch.py again skips kernels
#   without device trees as DTB sources, as update-aura 20261023-14 did;
# - debian-aurora's dracut modules: the USB4 router, the display chain, early
#   KMS, and the peripheral firmware admission;
# - aurora-platform's aurora-harden-grub, which keeps GRUB's lookups on the
#   startup disk (probing U-Boot's extra NVMe namespaces can wedge it);
# - installkernel hooks that run update-aura after a kernel is installed.
#
# PV: asahi-scripts tag, _p alarm-aurora's update-aura pkgrel.

ASAHI_SCRIPTS_PV=${PV%_p*}
ALARM_COMMIT="be012da2ee6d1a734b73100db87d07a0ed69a33e"
DEBIAN_COMMIT="a72623f0e3c70b407d5680339b375dc33d3d9e24"
# aurora-silicon/aurora-platform (alarm-aurora's aurora-firstboot pin)
PLATFORM_COMMIT="3ef4cd0df1703c17966f24f92a19431f85c492e9"

PYTHON_COMPAT=( python3_{12..14} )

inherit python-single-r1 systemd

DESCRIPTION="Aurora Silicon Stage 2 updater, firmware loading and initramfs integration"
HOMEPAGE="
	https://github.com/aurora-silicon/alarm-aurora
	https://github.com/asahi-alarm/asahi-scripts
"
SRC_URI="
	https://github.com/asahi-alarm/asahi-scripts/archive/refs/tags/${ASAHI_SCRIPTS_PV}.tar.gz
		-> asahi-scripts-${ASAHI_SCRIPTS_PV}.tar.gz
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/debian-aurora/archive/${DEBIAN_COMMIT}.tar.gz
		-> debian-aurora-${DEBIAN_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/aurora-platform/archive/${PLATFORM_COMMIT}.tar.gz
		-> aurora-platform-${PLATFORM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/asahi-scripts-${ASAHI_SCRIPTS_PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# The Stage 2 commit and guard are systemd units, and the initramfs is a
# systemd dracut initramfs. The upgrade offer names aurora-stub's commands.
# The Stage 2 SEP guard needs aurora-sep's identity mirror (aurora-sep 1-33).
RDEPEND="
	${PYTHON_DEPS}
	!sys-apps/asahi-scripts
	!<sys-apps/aurora-sep-1_p33
	app-arch/cpio
	app-arch/gzip
	app-arch/zstd
	sys-apps/dtc
	sys-apps/systemd
	sys-apps/util-linux
	sys-boot/aurora-stub-tools
	sys-kernel/dracut
	sys-kernel/installkernel[dracut]
"
BDEPEND="
	test? (
		${PYTHON_DEPS}
		sys-apps/dtc
	)
"

ALARM="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages"
DEBIAN="${WORKDIR}/debian-aurora-${DEBIAN_COMMIT}/packages"
PLATFORM="${WORKDIR}/aurora-platform-${PLATFORM_COMMIT}"

src_prepare() {
	default
	# Kernels without device trees here, such as ALARM's in a /boot shared
	# with it, are skipped as DTB sources again instead of refusing every
	# Stage 2 update; their DT ABI generations still count.
	pushd "${ALARM}/update-aura" >/dev/null || die
	eapply "${FILESDIR}"/${P}-skip-dtbless-kernels.patch
	popd >/dev/null || die
	# Aurora's ESP lookup, which reads aurora,efi-system-partition first.
	cp "${ALARM}/update-aura/functions.sh" functions.sh || die
	# Its UUID reader runs tr and head in the initramfs, which dracut only
	# carries when a module asks for them (mkinitcpio's busybox has both).
	sed -i -e '/^    inst_multiple cpio /s/$/ head tr/' \
		dracut/modules.d/99asahi-firmware/module-setup.sh || die
	grep -q 'inst_multiple cpio .* head tr$' \
		dracut/modules.d/99asahi-firmware/module-setup.sh || die "inst_multiple not patched"
}

src_compile() {
	emake PREFIX=/usr all
}

src_test() {
	cd "${ALARM}/update-aura" || die
	"${EPYTHON}" test_bootchain.py || die
	"${EPYTHON}" test_bootchain_arch.py || die
}

src_install() {
	# The tag's scripts and dracut modules; not its macsmc-battery units (UPower
	# owns the charge limit) or Arch's mkinitcpio and pacman pieces.
	emake PREFIX=/usr DESTDIR="${D}" install install-dracut install-udev-hwdb
	# As alarm-aurora: asahi-diagnose is replaced by Aurora's own tools, and
	# asahi-fwupdate runs asahi-fwextract, which Aurora does not ship.
	rm "${ED}"/usr/bin/{asahi-diagnose,asahi-fwupdate,update-m1n1} || die
	mv "${ED}"/usr/lib/udev/hwdb.d/65-autosuspend-override-{asahi,aurora}-sdhci.hwdb || die
	# asahi-firmware's initramfs hook mounts the extracted firmware here.
	keepdir /usr/lib/firmware/vendor

	# Aurora's trial-then-commit updater replaces the tag's update-m1n1, which
	# Aurora keeps as a link to it until 2027-02-28.
	local scripts="${ALARM}/update-aura"
	exeinto /usr/bin
	doexe "${scripts}/update-aura"
	dosym update-aura /usr/bin/update-m1n1
	insinto /usr/libexec/aurora
	doins "${scripts}/bootchain.py" "${scripts}/bootchain_arch.py"
	python_fix_shebang "${ED}/usr/libexec/aurora"
	exeinto /usr/libexec/aurora
	doexe "${scripts}/aurora-stage2-commit"
	systemd_dounit "${scripts}"/aurora-stage2-{commit.service,guard.service,guard.timer}
	insinto /usr/lib/systemd/system-preset
	doins "${scripts}/90-aurora-stage2.preset"
	# aurora-secboot stage1 build --enforce looks for this marker.
	insinto /usr/share/aurora
	newins - stage2-sign-hook < /dev/null
	# A login reminder when this Mac's boot stub, Stage 1 or Stage 2 is older
	# than the release Aurora pairs them with; aurora-stub-tools upgrades them.
	insinto /etc/profile.d
	doins "${scripts}/aurora-upgrade-offer.sh"

	# debian-aurora's initramfs modules (alarm-aurora's mkinitcpio hooks, for dracut).
	local dracut=/usr/lib/dracut/modules.d boot="${DEBIAN}/aurora-boot/dracut"
	exeinto "${dracut}/91aurora-usb4"
	doexe "${boot}/91aurora-usb4/module-setup.sh"
	exeinto "${dracut}/91aurora-display"
	doexe "${boot}/91aurora-display/module-setup.sh"
	exeinto "${dracut}/91aurora-early-kms"
	doexe "${boot}"/91aurora-early-kms/{module-setup.sh,aurora-early-kms.sh,aurora-early-kms-wait.sh}

	local firmware="${DEBIAN}/aurora-firmware"
	exeinto "${dracut}/98aurora-peripherals"
	doexe "${firmware}"/{module-setup.sh,admit-peripherals.sh}
	exeinto /usr/libexec/aurora
	newexe "${firmware}/aurora-peripheral-firmware.sh" peripheral-firmware
	insinto /usr/lib/modprobe.d
	doins "${firmware}/aurora-firmware-order.conf"
	systemd_dounit "${firmware}/aurora-peripherals.service"
	insinto /usr/lib/systemd/system-preset
	doins "${firmware}/90-aurora-peripherals.preset"

	insinto /usr/lib/dracut/dracut.conf.d
	doins "${FILESDIR}/90-aurora.conf"

	# Run by the kernel hooks once AURORA_HARDEN_GRUB=1 (/etc/default/update-m1n1).
	exeinto /usr/lib/aurora
	newexe "${PLATFORM}/images/harden-grub.py" aurora-harden-grub
	python_fix_shebang "${ED}/usr/lib/aurora/aurora-harden-grub"

	# installkernel runs postinst.d; with USE=systemd it runs kernel-install,
	# which runs install.d. Both orders put this after dracut and grub-mkconfig.
	exeinto /usr/lib/kernel/postinst.d
	newexe "${FILESDIR}/95-aurora-update-m1n1.postinst" 95-aurora-update-m1n1.install
	exeinto /usr/lib/kernel/install.d
	newexe "${FILESDIR}/95-aurora-update-m1n1.kernel-install" 95-aurora-update-m1n1.install

	insinto /etc/default
	newins "${FILESDIR}/update-m1n1.conf" update-m1n1
}

pkg_postinst() {
	# Aurora enables these from presets, as Fedora's %systemd_post does.
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-stage2-commit.service aurora-stage2-guard.timer \
			aurora-peripherals.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-stage2-commit.service, aurora-stage2-guard.timer and aurora-peripherals.service"
	fi

	elog "update-aura writes Aurora's Stage 2 (aura, this Mac's device tree and"
	elog "U-Boot) to the ESP as a trial; aurora-stage2-commit.service commits it"
	elog "after a successful boot. Only one installed OS may own Stage 2: set"
	elog "M1N1_UPDATE_DISABLED=1 in /etc/default/update-m1n1 on any other Linux"
	elog "sharing this ESP."
	elog
	elog "Once Gentoo's GRUB is installed as EFI/BOOT/BOOTAA64.EFI, set"
	elog "AURORA_HARDEN_GRUB=1 in /etc/default/update-m1n1 and run"
	elog "/usr/lib/aurora/aurora-harden-grub --flavor arch; kernel updates then"
	elog "reapply it after grub-mkconfig."

	# Show the upgrade offer once, as alarm-aurora's update-aura.install does.
	if [[ -z ${ROOT} ]]; then
		( AURORA_OFFER_FORCE=1 . "${EROOT}"/etc/profile.d/aurora-upgrade-offer.sh ) || :
	fi
}
