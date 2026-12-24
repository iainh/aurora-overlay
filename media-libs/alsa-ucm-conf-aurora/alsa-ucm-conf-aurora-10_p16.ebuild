# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's alsa-ucm-conf-asahi fork (aurora-silicon/alsa-ucm-conf-asahi at
# UCM_COMMIT, the alsa-ucm-conf-aurora pin in alarm-aurora's sources.json):
# Asahi's UCM profiles plus the J616s and J700 (MacBook Neo) cards and the
# AOP microphone. cs42l84/HiFi-jack.conf parks the Speaker Playback Mux on
# Secondary (alsa-ucm-conf-asahi#43), so a jack profile never routes headphone
# playback to unprotected speakers. The macaudio and apple_dcp profiles find
# their jack, speaker and display PCMs by front-end name (JackPCM.conf,
# SpeakerPCM.conf) instead of fixed device numbers. Replaces ::asahi's
# media-libs/alsa-ucm-conf-asahi, as Arch's conflicts=() does.
#
# PV: alsa-ucm-conf-asahi 10, _p alarm-aurora's pkgrel (10.aurora2-16).

UCM_COMMIT="b1584eef19460f94f270f11e1302ca99cadba7e8"

DESCRIPTION="Aurora ALSA UCM profiles for Apple Silicon Macs"
HOMEPAGE="
	https://github.com/aurora-silicon/alsa-ucm-conf-asahi
	https://github.com/aurora-silicon/alarm-aurora
"
SRC_URI="
	https://github.com/aurora-silicon/alsa-ucm-conf-asahi/archive/${UCM_COMMIT}.tar.gz
		-> ${P}.tar.gz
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

src_install() {
	# alarm-aurora's check()
	grep -qF "cset \"name='Speaker Playback Mux' 'Secondary'\"" \
		ucm2/conf.d/macaudio/cs42l84/HiFi-jack.conf ||
		die "cs42l84/HiFi-jack.conf does not park the speaker mux"
	local f
	for f in cs42l83/Headphones.conf cs42l84/Headphones.conf cs42l84/HiFi-jack.conf; do
		grep -qF 'Comment "External Headphones"' ucm2/conf.d/macaudio/${f} ||
			die "macaudio/${f} does not name the jack External Headphones"
	done
	for f in aop_audio.conf mic/HiFi.conf; do
		[[ -s ucm2/conf.d/aop_audio/${f} ]] || die "aop_audio/${f} is missing"
	done

	insinto /usr/share/alsa
	doins -r ucm2
	dodoc README.asahi README.J616s.md
}
