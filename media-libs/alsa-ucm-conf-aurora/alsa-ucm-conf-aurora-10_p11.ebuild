# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's alsa-ucm-conf-asahi fork (aurora-silicon/alsa-ucm-conf-asahi at
# UCM_COMMIT, the alsa-ucm-conf-aurora pin in alarm-aurora's sources.json):
# Asahi's UCM profiles plus the J616s and J700 (MacBook Neo) cards, with
# alarm-aurora's backport of alsa-ucm-conf-asahi#43 (cs42l84/HiFi-jack.conf
# parks the Speaker Playback Mux on Secondary, so a jack profile never routes
# headphone playback to unprotected speakers). Replaces ::asahi's
# media-libs/alsa-ucm-conf-asahi, as Arch's conflicts=() does.
#
# PV: alsa-ucm-conf-asahi 10, _p alarm-aurora's pkgrel (10.aurora2-11).

UCM_COMMIT="efcf20d5e72af5d7f65b422483c5aef251f0b975"
ALARM_COMMIT="7d6326c4c22d692dbbe10d8ddaef242e5480ca63"

DESCRIPTION="Aurora ALSA UCM profiles for Apple Silicon Macs"
HOMEPAGE="
	https://github.com/aurora-silicon/alsa-ucm-conf-asahi
	https://github.com/aurora-silicon/alarm-aurora
"
SRC_URI="
	https://github.com/aurora-silicon/alsa-ucm-conf-asahi/archive/${UCM_COMMIT}.tar.gz
		-> ${P}.tar.gz
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/alsa-ucm-conf-asahi-${UCM_COMMIT}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~arm64"

RDEPEND="
	!media-libs/alsa-ucm-conf-asahi
	>=media-libs/alsa-lib-1.2.1
	media-libs/alsa-ucm-conf
"

PATCHES=(
	"${WORKDIR}"/alarm-aurora-${ALARM_COMMIT}/packages/alsa-ucm-conf-aurora/0001-macaudio-cs42l84-HiFi-jack-park-the-speaker-mux-on-Secondary.patch
)

src_install() {
	# alarm-aurora's check()
	grep -qF "cset \"name='Speaker Playback Mux' 'Secondary'\"" \
		ucm2/conf.d/macaudio/cs42l84/HiFi-jack.conf ||
		die "cs42l84/HiFi-jack.conf does not park the speaker mux"

	insinto /usr/share/alsa
	doins -r ucm2
	dodoc README.asahi README.J616s.md
}
