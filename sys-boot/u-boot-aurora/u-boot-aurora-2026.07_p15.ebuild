# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora Silicon's U-Boot (aurora-wip), pinned as alarm-aurora's uboot-aurora
# 2026.07.aurora15. Its device trees come from sys-kernel/aurora-kernel.
UBOOT_COMMIT="0eb95ea82e8abf98a58edfde0d1c6ca77e8e27da"

inherit toolchain-funcs

DESCRIPTION="Aurora Silicon fork of Das U-Boot for Apple Silicon Macs"
HOMEPAGE="https://github.com/aurora-silicon/u-boot"
SRC_URI="https://github.com/aurora-silicon/u-boot/archive/${UBOOT_COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/u-boot-${UBOOT_COMMIT}"

LICENSE="GPL-2+"
SLOT="0"
KEYWORDS="~arm64"
RESTRICT="strip"

BDEPEND="
	app-alternatives/bc
	app-alternatives/yacc
	app-alternatives/lex
	dev-lang/swig
	dev-libs/openssl
	dev-python/pyelftools
	sys-apps/dtc
	virtual/pkgconfig
"
RDEPEND="
	!sys-boot/u-boot
	sys-apps/aurora-scripts
"

QA_PREBUILT="usr/lib/asahi-boot/u-boot-nodtb.bin"

src_configure() {
	tc-export_build_env
	emake HOSTCC="$(tc-getBUILD_CC)" CC="$(tc-getCC)" apple_m1_defconfig
	# mkeficapsule is not installed, and it needs gnutls built with pkcs11.
	sed -i 's/^CONFIG_TOOLS_MKEFICAPSULE=y$/# CONFIG_TOOLS_MKEFICAPSULE is not set/' .config || die
	emake HOSTCC="$(tc-getBUILD_CC)" CC="$(tc-getCC)" olddefconfig
}

src_compile() {
	# lld writes a wrong image size into the header.
	tc-ld-force-bfd
	# OpenSSL 4 dropped the ENGINE API the host image tools still call; the
	# stubs keep them building (alarm-aurora uboot-aurora).
	emake \
		HOSTCC="$(tc-getBUILD_CC)" \
		HOSTCFLAGS="${BUILD_CFLAGS} -DOPENSSL_ENGINE_STUBS" \
		CC="$(tc-getCC)" \
		LD="$(tc-getLD)" \
		CROSS_COMPILE=
}

src_install() {
	insinto /usr/lib/asahi-boot
	doins u-boot-nodtb.bin
}

pkg_postinst() {
	if [[ -z ${ROOT} && -x /usr/bin/update-m1n1 ]]; then
		/usr/bin/update-m1n1 ||
			ewarn "update-m1n1 kept the previous Stage 2; see its message above"
	else
		elog "Run update-m1n1 to stage this U-Boot in the ESP Stage 2."
	fi
}
