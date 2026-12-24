# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# speakerguardd 1.0 (speakerguardd v2), Aurora's in-graph speaker protection
# and the only program that takes the kernel's speaker interlock. Packaged as
# alarm-aurora's speakerguardd-v2 (1.0.0alpha.2-48, the speakerguardd-v2 pin in
# sources.json): the sgv2-core, sgv2-lv2, sgv2-supervisor and
# aurora-speaker-tuning crates, upstream's units renamed to speakerguardd-v2*
# (the names aurora-speaker-stack and aurora-speaker-upgrade use), and the
# helpers in /usr/libexec/speakerguardd-v2 (Fedora's layout, which
# aurora-speaker-upgrade finds without Arch's path edit). Every speaker unit is
# gated: the supervisor starts only on a qualified board whose kernel has the
# v2 interface; elsewhere the kernel holds the speakers at its floor. The
# microphone unit touches no speaker state and carries no gate.
#
# Arch enables the units with links shipped in /usr/lib; here presets do, and
# aurora-audio's migration applies them again on every install and upgrade.
# An upgrade restarts a running supervisor, as alarm-aurora's post_upgrade
# does; until it is back the kernel keeps the speakers at their floor.
#
# PV: speakerguardd 1.0.0-alpha.2, _p alarm-aurora's pkgrel (a later main commit).

SGD_COMMIT="2be6c1831cd503a1f8ff9d3e816c35935c02aeaa"

CRATES="
	adler2@2.0.1
	autocfg@1.5.1
	bitflags@2.13.2
	block-buffer@0.10.4
	cfg-if@1.0.5
	chacha20@0.10.2
	core_detect@1.0.0
	cpufeatures@0.2.17
	cpufeatures@0.3.1
	crc32fast@1.5.4
	crypto-common@0.1.7
	digest@0.10.7
	filetime@0.2.29
	flate2@1.1.10
	generic-array@0.14.7
	getrandom@0.4.3
	itoa@1.0.18
	libc@0.2.191
	libm@0.2.16
	memchr@2.8.3
	miniz_oxide@0.9.1
	num-traits@0.2.19
	proc-macro2@1.0.107
	proptest@1.12.0
	quote@1.0.47
	r-efi@6.0.0
	rand@0.10.3
	rand_core@0.10.1
	rand_xorshift@0.5.0
	regex-syntax@0.8.11
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.154
	sha2@0.10.9
	simd-adler32@0.3.10
	syn@3.0.9
	tar@0.4.46
	typenum@1.20.1
	unarray@0.1.4
	unicode-ident@1.0.27
	version_check@0.9.5
	zmij@1.0.23
"

RUST_MIN_VER="1.88.0"
PYTHON_COMPAT=( python3_{12..14} )

inherit cargo python-single-r1 systemd

DESCRIPTION="In-graph speaker protection for Apple Silicon Macs (speakerguardd v2)"
HOMEPAGE="https://github.com/aurora-silicon/speakerguardd"
SRC_URI="
	https://github.com/aurora-silicon/speakerguardd/archive/${SGD_COMMIT}.tar.gz
		-> speakerguardd-${SGD_COMMIT:0:12}.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/speakerguardd-${SGD_COMMIT}"

# aurora-speaker-tuning is based on aurora-audio-dsp by saku, also MIT.
LICENSE="MIT"
# Dependent crate licenses
LICENSE+=" Apache-2.0 MIT Unicode-3.0"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# The helpers run pw-link and pw-dump, alsactl and amixer, and loginctl.
# speakerguardd-provision reaches the seat user's manager through setpriv,
# which Gentoo's util-linux installs only with USE=caps; without it the
# session stop raises and aurora-speaker-upgrade refuses the switch.
# PipeWire: Aurora's 1.6.12-r100, whose patches are "pipewire-speaker-graph=3"
# (see media-video/pipewire); a stock PipeWire, older or newer, lacks them.
# The voicing graph sets soft-mute = false (speakerguardd#375), which only
# graph level 3 honours; on level 2 a mute still cuts the graph's input.
# 1016 and 1017 there also keep a speaker stream's first quantum and keep the
# speaker graph's LV2 run() off a freed buffer.
RDEPEND="
	${PYTHON_DEPS}
	media-sound/alsa-utils
	>=media-video/pipewire-1.6.12-r100[lv2]
	<media-video/pipewire-1.6.13
	sys-apps/systemd
	sys-apps/util-linux[caps]
"
BDEPEND="test? ( ${PYTHON_DEPS} )"
# aurora-audio keeps a jack Mac's built-in card on HiFi, which provisioning
# needs, and depends on this package.
PDEPEND="media-libs/aurora-audio"

# The crates this package ships; the rig and benchmark crates stay out.
SGD_CRATES=( -p sgv2-core -p sgv2-lv2 -p sgv2-supervisor -p aurora-speaker-tuning )

pkg_setup() {
	python-single-r1_pkg_setup
	rust_pkg_setup
}

src_prepare() {
	default

	# Upstream's units under alarm-aurora's names, with the programs where this
	# package installs them (the same edit as alarm-aurora's prepare()). The
	# edit works on a copy: test_provision.py reads upstream's units.
	local lx=/usr/libexec/speakerguardd-v2 u
	cp -r packaging/systemd "${WORKDIR}"/units || die
	cd "${WORKDIR}"/units || die
	sed -i -E \
		-e "s#/usr/libexec/speakerguardd/#${lx}/#g" \
		-e "s#^ExecStart=/usr/bin/speakerguardd #ExecStart=${lx}/speakerguardd #" \
		-e 's/\bspeakerguardd(-[a-z]+)?\.(service|path)\b/speakerguardd-v2\1.\2/g' \
		*.service *.path || die
	for u in speakerguardd*.{service,path}; do
		mv "${u}" "${u/speakerguardd/speakerguardd-v2}" || die
	done
	grep -q "^ExecStart=${lx}/speakerguardd \$SGV2_ARGS$" speakerguardd-v2.service ||
		die "speakerguardd-v2.service: ExecStart was not moved"
	grep -q '^CapabilityBoundingSet=.*CAP_SYS_ADMIN' speakerguardd-v2.service ||
		die "speakerguardd-v2.service: CapabilityBoundingSet lacks CAP_SYS_ADMIN"
	grep -q "^ExecStart=${lx}/speakerguardd-provision mic$" speakerguardd-v2-mic.service &&
		grep -Eq '^After=.*\bspeakerguardd-v2-provision\.service\b' speakerguardd-v2-mic.service &&
		! grep -q '^ExecCondition=' speakerguardd-v2-mic.service ||
		die "speakerguardd-v2-mic.service must follow provisioning and carry no speaker gate"
	# While first-boot speaker setup runs, the first desktop waits for it (speakerguardd#498).
	grep -q "^ExecStart=${lx}/speakerguardd-provision wait-ready --timeout 30$" speakerguardd-v2-ready.service &&
		grep -q '^WantedBy=graphical-session-pre.target$' speakerguardd-v2-ready.service ||
		die "speakerguardd-v2-ready.service: unexpected ExecStart or WantedBy"
	if grep -rn 'speakersafetyd\|/usr/bin/\|libexec/speakerguardd/\|=speakerguardd\.service' .; then
		die "a unit still names another daemon or an unmoved path"
	fi
}

src_compile() {
	cargo_src_compile "${SGD_CRATES[@]}"
}

src_test() {
	cargo_src_test "${SGD_CRATES[@]}"

	local t
	for t in provision wiring verify session; do
		"${EPYTHON}" -I packaging/session/test_${t}.py || die "test_${t}.py failed"
	done
}

src_install() {
	local lx=/usr/libexec/speakerguardd-v2 target=$(cargo_target_dir)

	exeinto "${lx}"
	doexe "${target}"/speakerguardd
	doexe packaging/session/speakerguardd-{provision,gate,selfcheck,session}
	python_fix_shebang "${ED}${lx}"
	insinto "${lx}"
	doins packaging/session/{wiring,gen}.py
	python_optimize "${ED}${lx}"

	dobin "${target}"/aurora-speaker-tuning

	# The protection unit for the PipeWire filter-chain. Every plugin the
	# bundle names must be the library installed beside it.
	if grep -ho 'lv2:binary <[^>]*>' crates/sgv2-lv2/lv2/sgv2.lv2/*.ttl | grep -v '<libsgv2_lv2.so>'; then
		die "the sgv2 bundle names a library this package does not install"
	fi
	insinto /usr/$(get_libdir)/lv2/sgv2.lv2
	doins crates/sgv2-lv2/lv2/sgv2.lv2/*.ttl
	exeinto /usr/$(get_libdir)/lv2/sgv2.lv2
	doexe "${target}"/libsgv2_lv2.so

	# The fleet gate, the macOS parity attestation, and the per-machine graphs
	# as reference data (provisioning generates the machine's own).
	insinto /usr/share/speakerguardd
	doins packaging/session/{gate,parity}.json
	insinto /usr/share/speakerguardd/pipewire
	doins packaging/pipewire/sgv2-*.conf
	insinto /usr/share/speakerguardd/wireplumber
	doins packaging/wireplumber/60-sgv2-*.conf

	local sd="${WORKDIR}"/units
	systemd_dounit "${sd}"/speakerguardd-v2{,-provision,-selfcheck,-switchtest,-seat,-sleep,-mic}.service
	systemd_dounit "${sd}"/speakerguardd-v2-seat.path
	systemd_douserunit "${sd}"/speakerguardd-v2-{session,graph,ready}.service
	# Real-time limits for the user manager and the audio units, so PipeWire,
	# WirePlumber and the session helper take real-time priority themselves
	# instead of asking rtkit, whose request limit login can exhaust.
	insinto /usr/lib/systemd/system/user@.service.d
	doins "${sd}"/user@.service.d/50-speakerguardd-rt.conf
	local u
	for u in pipewire wireplumber; do
		insinto /usr/lib/systemd/user/${u}.service.d
		doins "${sd}"/${u}.service.d/50-speakerguardd-rt.conf
	done
	insinto /usr/lib/systemd/system-preset
	newins "${FILESDIR}"/90-speakerguardd-v2.system.preset 90-speakerguardd-v2.preset
	insinto /usr/lib/systemd/user-preset
	newins "${FILESDIR}"/90-speakerguardd-v2.user.preset 90-speakerguardd-v2.preset

	dodoc README.md docs/{DESIGN,NEW-PLATFORM}.md packaging/etc/speakerguardd.conf.example
	dodoc crates/aurora-speaker-tuning/LICENSE-aurora-audio-dsp
}

pkg_postinst() {
	# Arch ships these enabled; the gate in every unit but the microphone's
	# decides whether anything runs.
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			speakerguardd-v2.service speakerguardd-v2-seat.path \
			speakerguardd-v2-sleep.service speakerguardd-v2-mic.service >/dev/null 2>&1 ||
			ewarn "Enable speakerguardd-v2.service, speakerguardd-v2-seat.path, speakerguardd-v2-sleep.service and speakerguardd-v2-mic.service"
		systemctl --root="${ROOT:-/}" --global --preset-mode=enable-only preset \
			speakerguardd-v2-graph.service speakerguardd-v2-session.service \
			speakerguardd-v2-ready.service >/dev/null 2>&1 ||
			ewarn "Run: systemctl --global enable speakerguardd-v2-graph.service speakerguardd-v2-session.service speakerguardd-v2-ready.service"
	fi
	# The microphone unit is new in 1.0.0_alpha2_p27 and the ready unit in
	# 1.0.0_alpha2_p48; aurora-audio's migration presets neither.
	local v
	for v in ${REPLACING_VERSIONS}; do
		if ver_test "${v}" -lt 1.0.0_alpha2_p27; then
			systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
				speakerguardd-v2-mic.service >/dev/null 2>&1 ||
				ewarn "Enable speakerguardd-v2-mic.service"
			break
		fi
	done
	for v in ${REPLACING_VERSIONS}; do
		if ver_test "${v}" -lt 1.0.0_alpha2_p48; then
			systemctl --root="${ROOT:-/}" --global --preset-mode=enable-only preset \
				speakerguardd-v2-ready.service >/dev/null 2>&1 ||
				ewarn "Run: systemctl --global enable speakerguardd-v2-ready.service"
			break
		fi
	done

	# alarm-aurora's post_upgrade: put the update to use at once. Only a
	# supervisor that runs is restarted, without waiting for it.
	if [[ -n ${REPLACING_VERSIONS} && -z ${ROOT} && -d /run/systemd/system ]]; then
		systemctl daemon-reload || :
		systemctl --no-block try-restart speakerguardd-v2.service || :
	fi

	elog "speakerguardd v2 starts only on a qualified Mac whose kernel has the"
	elog "v2 speaker interface; elsewhere the kernel keeps the speakers at its"
	elog "safe floor. 'speakerguardd-gate explain' (in /usr/libexec/speakerguardd-v2)"
	elog "prints the decision; aurora-speaker-upgrade moves a Mac to v2 with its"
	elog "own tuning at the next boot."
}
