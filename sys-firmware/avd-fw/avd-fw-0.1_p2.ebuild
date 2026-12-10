# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's open firmware for the Apple Video Decoder's Cortex-M3, at the
# commit alarm-aurora's avd-fw 0.1.aurora4-2 builds (7d6326c). The kernel's
# AVD driver loads apple/avd-fw-v<version>-t<tier>.bin and does not probe
# without it.
#
# Built with the system's LLVM 23. Aurora builds with LLVM 22 and checks
# the images against its hash manifest; LLVM 23 produces different bytes,
# so that check is left out. The kernel does not verify the images.
#
# PV: 0.1, _p alarm-aurora's pkgrel.

AVD_FW_COMMIT="c5c9d7a7f8857556f006814e48a883783b21d5b0"
LLVM_COMPAT=( 23 )

inherit llvm-r2

DESCRIPTION="Open replacement firmware for the Apple Video Decoder (AVD) on Apple Silicon"
HOMEPAGE="https://github.com/aurora-silicon/avd-fw"
SRC_URI="
	https://github.com/aurora-silicon/avd-fw/archive/${AVD_FW_COMMIT}.tar.gz
		-> avd-fw-${AVD_FW_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/avd-fw-${AVD_FW_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
# The images are bare-metal Cortex-M3 code, not host binaries.
RESTRICT="strip"

# clang cross-compiles to arm-none-eabi; meson.build runs llvm-objcopy.
BDEPEND="
	>=dev-build/meson-1.4.0
	$(llvm_gen_dep '
		llvm-core/clang:${LLVM_SLOT}[llvm_targets_ARM]
		llvm-core/lld:${LLVM_SLOT}
		llvm-core/llvm:${LLVM_SLOT}[llvm_targets_ARM]
	')
"

src_configure() {
	# The host's flags target aarch64 Linux, not the Cortex-M3. llvm.ini
	# sets the firmware's flags; Meson's defaults (-O2, no -g) match
	# upstream's Makefile.
	unset CFLAGS CPPFLAGS LDFLAGS
	# llvm-r2 put LLVM 23's bin directory first in PATH, so llvm.ini's clang
	# is that one.
	meson setup --cross-file "${S}"/llvm.ini --prefix="${EPREFIX}"/usr \
		"${S}" "${WORKDIR}"/build || die
}

src_compile() {
	meson compile -C "${WORKDIR}"/build || die
}

src_test() {
	meson test -C "${WORKDIR}"/build || die
}

src_install() {
	DESTDIR="${D}" meson install -C "${WORKDIR}"/build || die
	# Meson installs custom_target outputs 0755; these are firmware blobs.
	fperms 0644 /usr/lib/firmware/apple/avd-fw-{v2-t0,v3-t0,v3-t1,v3-t2,v4-t0,v5-t0,v5-t1,v5-t2}.bin
}
