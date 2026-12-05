# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's alsa-ucm-conf-asahi fork (aurora-silicon/alsa-ucm-conf-asahi at
# UCM_COMMIT, the alsa-ucm-conf-aurora pin in alarm-aurora's sources.json):
# Asahi's UCM profiles plus the J616s and J700 (MacBook Neo) cards. Replaces
# ::asahi's media-libs/alsa-ucm-conf-asahi, as Arch's conflicts=() does.
#
# PV: alsa-ucm-conf-asahi 10, _p alarm-aurora's pkgrel (10.aurora2-10).

UCM_COMMIT="efcf20d5e72af5d7f65b422483c5aef251f0b975"

DESCRIPTION="Aurora ALSA UCM profiles for Apple Silicon Macs"
HOMEPAGE="https://github.com/aurora-silicon/alsa-ucm-conf-asahi"
SRC_URI="https://github.com/aurora-silicon/alsa-ucm-conf-asahi/archive/${UCM_COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/alsa-ucm-conf-asahi-${UCM_COMMIT}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~arm64"

RDEPEND="
	!media-libs/alsa-ucm-conf-asahi
	>=media-libs/alsa-lib-1.2.1
	media-libs/alsa-ucm-conf
"

src_install() {
	insinto /usr/share/alsa
	doins -r ucm2
	dodoc README.asahi README.J616s.md
}
