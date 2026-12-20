# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# alarm-aurora's aurora-gamemode, a split package of aurora-firstboot
# 0.1.13-21: aurora-platform's install-gamemode target. /etc/gamemode.ini
# pins a game's threads to the P cores (GameMode picks the CPUs within 10 %
# of the fastest, all 10 P cores on the M4 Pro) and keeps schedutil instead
# of GameMode's default performance governor. PV is the pkgver, _p the pkgrel.

PYTHON_COMPAT=( python3_{12..15} )

inherit python-any-r1

PLATFORM_COMMIT="661f308941e2331d4dc404cbcc8896e8e7a638fe"

DESCRIPTION="GameMode defaults for Apple silicon: games on the P cores, schedutil kept"
HOMEPAGE="https://github.com/aurora-silicon/aurora-platform"
SRC_URI="
	https://github.com/aurora-silicon/aurora-platform/archive/${PLATFORM_COMMIT}.tar.gz
		-> aurora-platform-${PLATFORM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-platform-${PLATFORM_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="games-util/gamemode"
BDEPEND="test? ( ${PYTHON_DEPS} )"

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_compile() {
	:
}

src_test() {
	# Replays GameMode's pin-set rule on each Mac's core frequencies.
	"${EPYTHON}" -I tests/test_gamemode_config.py || die
}

src_install() {
	emake install-gamemode DESTDIR="${D}" PREFIX="${EPREFIX}/usr" \
		SYSCONFDIR="${EPREFIX}/etc"
	# The Makefile installs the doc under aurora-gamemode; use ${PF}.
	mv "${ED}/usr/share/doc/aurora-gamemode" "${ED}/usr/share/doc/${PF}" || die
}

pkg_postinst() {
	elog "GameMode reads /etc/gamemode.ini when a game requests it; a user's"
	elog "~/.config/gamemode.ini overrides it. Check while a game runs with:"
	elog "  gamemoded -s"
}
