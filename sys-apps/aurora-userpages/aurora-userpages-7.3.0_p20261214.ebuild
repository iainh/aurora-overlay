# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# userpages from the aurora-kernel tree, as alarm-aurora's linux-aurora
# builds its aurora-userpages split package. It includes the tree's prctl.h,
# so PV and AURORA_COMMIT follow sys-kernel/aurora-kernel: the private
# PR_AURORA_*_PAGE_SIZE numbers are not a stable ABI.
#
# The kernel turns the feature on unless booted with user4k=off, so
# ALARM's GRUB drop-in is left out.

inherit toolchain-funcs

AURORA_COMMIT="240a807d22a510d62d15d565683de1136839c2eb"

DESCRIPTION="Run programs with 4K userspace pages on the Aurora kernel"
HOMEPAGE="https://github.com/aurora-silicon/linux/tree/main/tools/aurora-userpages"
# The aurora-kernel source archive of the same commit.
SRC_URI="
	https://github.com/aurora-silicon/linux/archive/${AURORA_COMMIT}.tar.gz
		-> aurora-linux-${AURORA_COMMIT}.tar.gz
"
S="${WORKDIR}/linux-${AURORA_COMMIT}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"

src_unpack() {
	# Two files of a 286 MB archive: the launcher and the prctl numbers.
	tar -xzf "${DISTDIR}/aurora-linux-${AURORA_COMMIT}.tar.gz" -C "${WORKDIR}" \
		"linux-${AURORA_COMMIT}/tools/aurora-userpages" \
		"linux-${AURORA_COMMIT}/include/uapi/linux/prctl.h" || die
}

src_compile() {
	emake -C tools/aurora-userpages CC="$(tc-getCC)"
}

src_install() {
	dobin tools/aurora-userpages/userpages
	dodoc tools/aurora-userpages/README.rst
}

pkg_postinst() {
	if [[ -z ${ROOT} ]] && ! userpages 4k true 2>/dev/null; then
		ewarn "This kernel refuses 4K userspace pages. Boot an Aurora kernel"
		ewarn "without user4k=off on its command line."
	fi
}
