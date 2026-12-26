# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# What a system installed by the native Aurora installer needs from
# aurora-platform, as alarm-aurora's aurora-firstboot and aurora-power-budget
# packages: the initramfs side that unlocks or encrypts the root and gives an
# installation its own file system IDs, the first-boot owner setup, and the
# CPU power budget behind each power profile. The first-boot units only act on
# an installer image (/etc/aurora/image-layout, /var/lib/aurora/firstboot).
#
# aurora-harden-grub, which install-common also installs, belongs to
# sys-apps/aurora-scripts.
#
# PV: aurora-platform's version, _p alarm-aurora's aurora-firstboot pkgrel.

PLATFORM_COMMIT="94ff350e9f6370fc8ecc8263f1b17cd84c3f77af"

PYTHON_COMPAT=( python3_{12..14} )

inherit python-single-r1 udev

DESCRIPTION="Aurora's root encryption, first-boot owner setup and power budget"
HOMEPAGE="https://github.com/aurora-silicon/aurora-platform"
SRC_URI="
	https://github.com/aurora-silicon/aurora-platform/archive/${PLATFORM_COMMIT}.tar.gz
		-> aurora-platform-${PLATFORM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-platform-${PLATFORM_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# The root converter needs cryptsetup 2.8; the initramfs unlock needs
# systemd-cryptsetup, keyctl, lsblk and a full awk.
RDEPEND="
	${PYTHON_DEPS}
	app-admin/sudo
	app-alternatives/awk
	sys-apps/aurora-scripts
	sys-apps/kbd
	sys-apps/keyutils
	sys-apps/shadow
	sys-apps/systemd[cryptsetup]
	sys-apps/util-linux
	>=sys-fs/cryptsetup-2.8
	sys-fs/btrfs-progs
	sys-fs/e2fsprogs
	sys-kernel/dracut
	sys-power/power-profiles-daemon
	sys-process/procps
"

src_compile() {
	# The Makefile's default target installs.
	:
}

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr SYSCONFDIR=/etc LOCALSTATEDIR=/var \
		install-common install-dracut install-power
	rm "${ED}"/usr/lib/aurora/aurora-harden-grub || die
	python_fix_shebang "${ED}"/usr/libexec/aurora
	mkdir "${ED}/usr/share/doc/${PF}" || die
	mv "${ED}"/usr/share/doc/{aurora-firstboot,aurora-power-budget} "${ED}/usr/share/doc/${PF}" || die
	# A glob, so a version bump does not touch the configuration file.
	sed -i "s|/usr/share/doc/aurora-power-budget/|/usr/share/doc/${PN}-*/aurora-power-budget/|" \
		"${ED}"/etc/aurora/power-modes.conf || die

	insinto /usr/lib/systemd/system-preset
	newins - 90-aurora-platform.preset <<-EOF
		enable aurora-firstboot.service
		enable aurora-initrd-keymap.path
		enable aurora-power-budget.service
		enable aurora-power-modes.service
	EOF
}

pkg_postinst() {
	udev_reload
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-firstboot.service aurora-initrd-keymap.path \
			aurora-power-budget.service aurora-power-modes.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-power-budget.service and aurora-power-modes.service"
	fi
}

pkg_postrm() {
	udev_reload
}
