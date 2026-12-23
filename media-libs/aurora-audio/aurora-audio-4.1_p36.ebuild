# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's asahi-audio fork (aurora-silicon/asahi-audio at AUDIO_COMMIT, the
# aurora-audio pin in alarm-aurora's sources.json), packaged as alarm-aurora's
# aurora-audio 4.1.aurora2-36: the built-in microphone DSP graphs, headphone
# jack and card routing rules, period-interrupt scheduling for the speaker PCMs
# and the MCA, J616, J813 and J873 headphone jacks (99-aurora-speaker-irq.conf),
# PipeWire's graph quantum capped at 1024 frames (90-aurora-max-quantum.conf),
# and aurora-speaker-stack.
#
# The raw speaker PCM (the speaker card's PCM 1) is never a default sink or a
# stream's fallback target (aurora-raw-speakers.lua), so before speakerguardd
# v2 owns the speakers nothing plays to them unprotected at 100 %. The jack and
# the speaker sinks start at 50 % on the desktop's cubic scale
# (device.routes.default-sink-volume and aurora-speaker-default.lua).
#
# Speakers: Aurora's 0001-install-no-speaker-graphs.patch installs no Asahi
# speaker graph, speaker FIR or raw speaker volume lock for any Mac.
# speakerguardd v2 (media-sound/speakerguardd) owns the speakers and builds
# their graph from the Mac's own Apple tuning. On the M4 Pro this means the
# J616s speakers run on speakerguardd v2; the J614s speakers are disabled in
# the device tree, and nothing here creates a speaker path for them.
#
# Not packaged: aurora-audio-legacy-speakers (the Asahi speaker DSP for the
# speakersafetyd opt-out, which aurora-speaker-stack installs only through
# pacman or dnf), and the mkinitcpio snd-seq snippet and its pacman hook,
# which only Fedora's and Arch's modprobe rules need (debian-aurora drops it
# too). Replaces ::asahi's media-libs/asahi-audio, as Arch's conflicts=().
#
# PV: asahi-audio 4.1, _p alarm-aurora's pkgrel.

AUDIO_COMMIT="d7bc2c239e20653d3dbcace1bc18f805ee044104"
ALARM_COMMIT="be012da2ee6d1a734b73100db87d07a0ed69a33e"
PYTHON_COMPAT=( python3_{12..14} )

inherit python-single-r1

DESCRIPTION="Aurora PipeWire/WirePlumber microphone, jack and card profiles for Apple Silicon"
HOMEPAGE="
	https://github.com/aurora-silicon/asahi-audio
	https://github.com/aurora-silicon/alarm-aurora
"
SRC_URI="
	https://github.com/aurora-silicon/asahi-audio/archive/${AUDIO_COMMIT}.tar.gz
		-> ${P}.tar.gz
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/asahi-audio-${AUDIO_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# aurora-speaker-stack's migration masks speakersafetyd.service when it is
# installed; Arch never conflicts with speakersafetyd, so neither does this.
RDEPEND="
	${PYTHON_DEPS}
	!media-libs/asahi-audio
	media-libs/alsa-ucm-conf-aurora
	>=media-libs/bankstown-lv2-1.1.0
	>=media-libs/lsp-plugins-1.2.37-r100[lv2]
	media-libs/triforce-lv2
	>=media-sound/alsa-utils-1.2.16-r100
	>=media-sound/speakerguardd-1.0.0_alpha2_p13
	>=media-video/pipewire-1.6.11-r100[extra,lv2,sound-server]
	>=media-video/wireplumber-0.5.16
	sys-apps/aurora-speaker-upgrade
	sys-apps/systemd
	sys-auth/rtkit
"

ALARM="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages/aurora-audio"

PATCHES=(
	"${ALARM}"/0001-install-no-speaker-graphs.patch
)

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr install

	# The speaker path belongs to speakerguardd v2 (alarm-aurora's check()).
	if [[ -n $(find "${ED}"/usr/share/asahi-audio \( -name 'graph*.json' -o -name '*.wav' \) -print) ]]; then
		die "a speaker graph or speaker FIR is installed"
	fi
	# Its comments name RawSpeakers and asahi-lock-volume.lua; only rules count.
	local wp="${ED}"/usr/share/wireplumber/wireplumber.conf.d/99-asahi.conf
	if grep -Ev '^[[:space:]]*#' "${wp}" |
		grep -Eq 'graph[^"/]*\.json|RawSpeakers|asahi-lock-volume'; then
		die "99-asahi.conf still creates or locks a speaker path"
	fi
	# asahi-audio#57: never restore a stored "off" profile on the Mac cards.
	grep -qF 'session.dont-restore-off-profile = true' "${wp}" ||
		die "99-asahi.conf lacks the jack fix (asahi-audio#57)"
	# The raw speaker PCM is never a default; sinks start at 50 %.
	local f
	for f in default-nodes/aurora-raw-speakers.lua node/aurora-speaker-default.lua; do
		[[ -s ${ED}/usr/share/wireplumber/scripts/${f} ]] || die "${f} is not installed"
	done
	grep -qF 'device.routes.default-sink-volume = 0.125' "${wp}" ||
		die "99-asahi.conf lacks the 50 % default sink volume"

	insinto /usr/share/wireplumber/wireplumber.conf.d
	doins "${ALARM}"/99-aurora-speaker-irq.conf
	# 2048-frame clients no longer raise the graph quantum and starve
	# low-buffer playback.
	insinto /usr/share/pipewire/pipewire.conf.d
	doins "${ALARM}"/90-aurora-max-quantum.conf

	python_doscript "${ALARM}"/aurora-speaker-stack
	doman "${ALARM}"/aurora-speaker-stack.8
	dodoc README.md README.J616s.md
	newdoc "${ALARM}"/README.md README.aurora.md
}

pkg_postinst() {
	# alarm-aurora's post_install and post_upgrade: unless the user chose
	# speakersafetyd in /etc/aurora/speaker-stack.conf, mask the legacy speaker
	# units and apply the speakerguardd v2 and aurora-speaker-upgrade presets.
	local args=()
	if [[ -n ${ROOT} ]]; then
		args=( --root "${EROOT}" --config "${EROOT}/etc/aurora/speaker-stack.conf" )
	fi
	"${EROOT}"/usr/bin/aurora-speaker-stack "${args[@]}" migrate --on-upgrade ||
		ewarn "aurora-speaker-stack migrate failed; run it again as root"

	elog "speakerguardd v2 drives the built-in speakers. 'aurora-speaker-stack status'"
	elog "shows the speaker stack; the speakersafetyd opt-out is not supported on"
	elog "Gentoo (its speaker DSP package is not packaged)."
}
