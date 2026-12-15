# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora Silicon's U-Boot (aurora-wip), pinned as alarm-aurora's uboot-aurora
# 2026.07.aurora15-6 (PV: _p version, _p pkgrel). Its device trees come from
# sys-kernel/aurora-kernel.
UBOOT_COMMIT="870bd78147ddbce0f8ef2e3aceb05f099df3835b"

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
	>=sys-apps/aurora-scripts-20261023_p24
"

QA_PREBUILT="usr/lib/aurora-boot/u-boot-nodtb.bin"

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
	insinto /usr/lib/aurora-boot
	doins u-boot-nodtb.bin
	# Aurora keeps the old path until 2027-02-28 for updaters that read it.
	dosym ../aurora-boot/u-boot-nodtb.bin /usr/lib/asahi-boot/u-boot-nodtb.bin
}

pkg_postinst() {
	if [[ -z ${ROOT} && -x /usr/bin/update-aura ]]; then
		/usr/bin/update-aura ||
			ewarn "update-aura kept the previous Stage 2; see its message above"
	else
		elog "Run update-aura to stage this U-Boot in the ESP Stage 2."
	fi
}
