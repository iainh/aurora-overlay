# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# speakerguardd's aurora-speaker-upgrade (packaging/upgrade at SGD_COMMIT, the
# aurora-speaker-upgrade pin in alarm-aurora's sources.json), packaged as
# alarm-aurora's 0.1-0.63. At boot it fetches this Mac's tuning from the
# pinned macOS restore image and moves the speakers to speakerguardd v2 when
# the tuning passes the silent self-check; a refused Mac keeps its speakers at
# the kernel's floor. Enabled by alarm-aurora's preset. The unit starts once
# local filesystems and sound are up, without holding multi-user.target or
# the Stage 2 commit; when the restore image is not reachable yet it retries
# in the same session after 30 s, 1, 2, 5 and 10 minutes.
#
# speakerguardd installs its helpers in /usr/libexec/speakerguardd-v2, the
# first place upstream's LIBEXEC looks, so Arch's path edit is not needed.
#
# PV: 0.1, _p alarm-aurora's pkgrel.

SGD_COMMIT="2be6c1831cd503a1f8ff9d3e816c35935c02aeaa"
ALARM_COMMIT="70498a3386a15dd04747a85aa72237ff85657368"
PYTHON_COMPAT=( python3_{12..14} )

inherit python-single-r1 systemd

DESCRIPTION="Move Apple Silicon speakers to speakerguardd v2 with the Mac's own tuning"
HOMEPAGE="https://github.com/aurora-silicon/speakerguardd/tree/main/packaging/upgrade"
SRC_URI="
	https://github.com/aurora-silicon/speakerguardd/archive/${SGD_COMMIT}.tar.gz
		-> speakerguardd-${SGD_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/speakerguardd-${SGD_COMMIT}/packaging/upgrade"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# speakerguardd (the protection it switches to) comes with aurora-audio, which
# depends on both, as on Arch. The first-boot switch calls speakerguardd's
# 'preparing-on', which holds the first desktop and which speakerguardd older
# than 1.0.0_alpha2_p48 lacks (Arch's conflicts=()).
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep 'dev-python/cryptography[${PYTHON_USEDEP}]')
	app-arch/lzfse
	media-sound/alsa-utils
	sys-apps/systemd
	sys-apps/util-linux
"
BDEPEND="test? ( ${RDEPEND} )"
RDEPEND+=" !<media-sound/speakerguardd-1.0.0_alpha2_p48"

# The tests read the host's speakerguardd.conf without it.
PATCHES=( "${FILESDIR}"/${P}-test-v2-conf.patch )

src_compile() {
	:
}

src_test() {
	"${EPYTHON}" -I -m unittest discover -s tests || die
}

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr UNITDIR="$(systemd_get_systemunitdir)" install
	python_fix_shebang "${ED}"/usr/bin/aurora-speaker-upgrade
	python_optimize "${ED}"/usr/lib/aurora-speaker-upgrade

	insinto /usr/lib/systemd/system-preset
	doins "${WORKDIR}"/alarm-aurora-${ALARM_COMMIT}/packages/aurora-speaker-upgrade/90-aurora-speaker-upgrade.preset

	dodoc README.md
}

pkg_postinst() {
	# alarm-aurora's post_install: apply the preset, as Fedora's systemd_post does.
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-speaker-upgrade.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-speaker-upgrade.service"
	fi

	elog "'aurora-speaker-upgrade --check' is a dry run that writes nothing."
}
