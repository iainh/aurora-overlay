# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Inspect and manage Aurora's Linux-side Secure Enclave and xART state (the
# Touch ID keybag and xART guard list), like xartutil on macOS.
# `aurora-xart reset-touchid` is the documented way to start Touch ID over.
# Pinned as alarm-aurora's aurora-xart 0.2.0-4 (sources.json). PV: pkgver, _p
# the pkgrel.
XART_COMMIT="62075a898a1cbf44a6de28a6c561a82421c84870"

PYTHON_COMPAT=( python3_{12..14} )

inherit optfeature python-single-r1

DESCRIPTION="Inspect and manage the Secure Enclave and xART state on Apple Silicon Macs"
HOMEPAGE="https://github.com/aurora-silicon/aurora-xart"
SRC_URI="https://github.com/aurora-silicon/aurora-xart/archive/${XART_COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/${PN}-${XART_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

RDEPEND="${PYTHON_DEPS}"
BDEPEND="test? ( ${PYTHON_DEPS} )"

src_compile() { :; }

src_test() {
	emake PYTHON="${EPYTHON}" check
}

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr install
	python_fix_shebang "${ED}/usr/bin/aurora-xart"
}

pkg_postinst() {
	optfeature "opening the Touch ID sensor before judging a stored keybag" sys-auth/fprintd
}
