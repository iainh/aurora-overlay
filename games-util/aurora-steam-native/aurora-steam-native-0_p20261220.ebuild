# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# alarm-aurora's aurora-steam-native and steam packages (pkgver
# 0.r202612202008.048670c2edc): the launcher for Valve's native ARM64 Linux
# client, which runs it and its games in a 4 KiB page process tree. Nothing
# from Valve is packaged; `steam` installs the client for each user on its
# first start, checked against Valve's manifest.
#
# Two preload libraries go beside the launch loop: steam-shader-cache.so lets
# the client recognise Borealis shader caches, so Vulkan shader pre-caching
# replays on Mesa; remote-play.so and remote-play-va.so give the native
# streaming client H.264 decoding through FFmpeg and VA-API, which Apple AVD
# needs (media-libs/libva-v4l2-request-avd), since it only takes parsed slices.
#
# Windows games run through app-emulation/aurora-proton, whose FEX runs
# inside Wine. Steam's own FEX, for x86 Linux games, is not packaged here.

PYTHON_COMPAT=( python3_{12..15} )

inherit desktop python-single-r1 toolchain-funcs xdg

STEAM_NATIVE_COMMIT="048670c2edc9e220a12d503079c1d89843ef4973"
ALARM_COMMIT="be012da2ee6d1a734b73100db87d07a0ed69a33e"

DESCRIPTION="Valve's native ARM64 Steam client in a 4 KiB page process tree"
HOMEPAGE="https://github.com/aurora-silicon/aurora-steam-native"
SRC_URI="
	https://github.com/aurora-silicon/aurora-steam-native/archive/${STEAM_NATIVE_COMMIT}.tar.gz
		-> aurora-steam-native-${STEAM_NATIVE_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-steam-native-${STEAM_NATIVE_COMMIT}"
# The launchers, patch and tests alarm-aurora adds.
ALARM_DIR="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages/aurora-steam-native"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="gamemode test"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
RESTRICT="!test? ( test )"

# Valve's runtime bundles libibus and lsof for x86 only; the ARM64 client
# takes them from the host (steamwebhelper links libibus-1.0.so.5, and the
# client runs lsof for its web UI transport). Its UI modules link GTK 2, and
# its embedded browser renders through Zink. aurora-play is GTK 4 and
# libadwaita through PyGObject. steam registers games with GameMode through
# systemd's busctl; aurora-gamemode pins them to the P cores. The Remote Play
# decoder links the host's FFmpeg with VA-API.
DEPEND="
	media-libs/libva:=
	media-video/ffmpeg:=[vaapi]
"
RDEPEND="
	${DEPEND}
	${PYTHON_DEPS}
	app-i18n/ibus
	gui-libs/gtk:4[introspection]
	gui-libs/libadwaita[introspection]
	media-libs/mesa[video_cards_zink,vulkan]
	media-libs/openal
	media-libs/vulkan-loader
	sys-apps/aurora-userpages
	sys-process/lsof
	x11-libs/gtk+:2
	$(python_gen_cond_dep '
		dev-python/pygobject:3[${PYTHON_USEDEP}]
	')
	gamemode? (
		games-util/aurora-gamemode
		games-util/gamemode
		sys-apps/systemd
	)
"
# The Remote Play test builds its fake streaming client against GBM.
BDEPEND="
	virtual/pkgconfig
	test? (
		${RDEPEND}
		dev-util/desktop-file-utils
	)
"

LIBDIR=/usr/lib/aurora-steam-native

src_unpack() {
	unpack "aurora-steam-native-${STEAM_NATIVE_COMMIT:0:12}.tar.gz"
	tar -xzf "${DISTDIR}/alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz" -C "${WORKDIR}" \
		"alarm-aurora-${ALARM_COMMIT}/packages/aurora-steam-native" || die
}

src_prepare() {
	# aurora-play starts the system `steam`, so Proton preparation runs.
	eapply "${ALARM_DIR}/native-proton.patch"
	default
	find . -name __pycache__ -prune -exec rm -rf {} + || die

	mkdir "${T}/launchers" || die
	sed -e "s,@LIBDIR@,${LIBDIR}," -e 's,@USERPAGES@,/usr/bin/userpages,' \
		-e 's|@USER4K_HINT@|boot the Aurora kernel without user4k=off on its command line|' \
		"${ALARM_DIR}/steam" > "${T}/launchers/steam" || die
	# The GameMode watcher is started as `exec -a aurora-steam-gamemode
	# python3`. Gentoo's python3 is python-exec, which picks the interpreter
	# from argv[0] and fails for that name, so name the interpreter itself.
	sed -i "s|exec -a aurora-steam-gamemode python3 |exec -a aurora-steam-gamemode ${PYTHON} |" \
		"${T}/launchers/steam" || die
	grep -q "exec -a aurora-steam-gamemode ${PYTHON} " "${T}/launchers/steam" ||
		die "the GameMode watcher line changed"
	sed "s,@LIBDIR@,${LIBDIR}," "${ALARM_DIR}/aurora-play" > "${T}/launchers/aurora-play" || die
	sed "s,@PROTON@,/usr/share/aurora-proton/current," "${ALARM_DIR}/prepare-proton" \
		> "${T}/launchers/prepare-proton" || die
	local launcher
	for launcher in steam aurora-play prepare-proton; do
		bash -n "${T}/launchers/${launcher}" || die
		! grep -n '@[A-Z0-9_]*@' "${T}/launchers/${launcher}" || die "unsubstituted ${launcher}"
	done
}

src_compile() {
	tc-export CC
	emake -C remote-play
	emake -C shader-cache
}

src_test() {
	emake -C remote-play check
	emake -C shader-cache check
	desktop-file-validate "${ALARM_DIR}/steam.desktop" \
		share/applications/org.aurorasilicon.Play.desktop || die
	# The launch environment test compares LD_PRELOAD exactly, so it runs
	# without the sandbox's libsandbox.so.
	SANDBOX_ON=0 env -u LD_PRELOAD "${EPYTHON}" -I tests/test-steam-native4k-launch-env.py ||
		die "tests/test-steam-native4k-launch-env.py failed"
	local t
	for t in tests/test-offline-installer.py tests/test-aurora-play-settings.py \
			tests/test-aurora-core-pinner.py tests/test-aurora-fex-vk.py \
			tests/test-steam-helper-modes.py; do
		"${EPYTHON}" -I "${t}" || die "${t} failed"
	done
	"${EPYTHON}" -I "${ALARM_DIR}/test-play.py" bin/aurora-play || die
	"${EPYTHON}" -I "${ALARM_DIR}/test-installer.py" install-steam-arm64.py || die
}

src_install() {
	exeinto "${LIBDIR}"
	doexe install-steam-arm64.py "${T}/launchers/prepare-proton"
	exeinto "${LIBDIR}/bin"
	doexe bin/steam-native4k bin/aurora-play bin/aurora-fex-vk bin/aurora-core-pin
	exeinto "${LIBDIR}/libexec"
	doexe libexec/steam-native4k-launch-loop.sh libexec/aurora-core-pinner
	# The launch loop preloads these from its own directory.
	emake -C remote-play install DESTDIR="${D}" libexecdir="${LIBDIR}/libexec"
	emake -C shader-cache install DESTDIR="${D}" libexecdir="${LIBDIR}/libexec"
	[[ -x ${ED}${LIBDIR}/libexec/steam-shader-cache.so ]] || die
	insinto "${LIBDIR}"
	doins "${ALARM_DIR}/proton-env"
	# install-steam-arm64.py copies these into each user's prefix.
	insinto "${LIBDIR}/share/applications"
	doins share/applications/steam-native-arm64.desktop \
		share/applications/org.aurorasilicon.Play.desktop
	insinto "${LIBDIR}/share/icons/hicolor/scalable/apps"
	doins share/icons/hicolor/scalable/apps/org.aurorasilicon.Play.svg
	python_fix_shebang "${ED}${LIBDIR}"

	dobin "${T}/launchers/steam" "${T}/launchers/aurora-play"
	dosym -r "${LIBDIR}/bin/aurora-fex-vk" /usr/bin/aurora-fex-vk
	dosym -r "${LIBDIR}/bin/aurora-core-pin" /usr/bin/aurora-core-pin

	domenu "${ALARM_DIR}/steam.desktop" share/applications/org.aurorasilicon.Play.desktop
	doicon -s scalable share/icons/hicolor/scalable/apps/org.aurorasilicon.Play.svg

	dodoc README.md docs/fex-vulkan-thunks.md docs/heterogeneous-core-pinner.md
}

pkg_postinst() {
	xdg_pkg_postinst
	elog "The first start of steam downloads Valve's ARM64 client into"
	elog "~/.local/share/Steam-ARM64. Install app-emulation/aurora-proton and select"
	elog "Aurora-Proton11-9 in a game's Compatibility settings for Windows games."
}
