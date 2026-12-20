# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's tools for upgrading a Mac's Aurora boot stub (its macOS startup
# firmware) and Stage 1 from Linux: aurora-stub and apfuse from
# aurora-silicon/apfs, and aurora-upgrade from aurora-silicon/aurora-installer.
# Based on alarm-aurora's aurora-stub-tools 0.1.0-2 (PV: first _p the
# pkgrel), which installs the beta (Testing) channel's Stage 1 metadata keys,
# but pinned to the 2026-12-20 heads of apfs and aurora-installer (second _p)
# for the single-stub upgrade fixes made after alarm-aurora's pins.

CRATES="
	autocfg@1.5.1
	base64@0.22.1
	block-buffer@0.10.4
	cfg-if@1.0.5
	chrono@0.4.45
	cpufeatures@0.2.17
	crypto-common@0.1.7
	curve25519-dalek-derive@0.1.1
	curve25519-dalek@4.1.3
	digest@0.10.7
	ed25519-dalek@2.2.0
	ed25519@2.2.3
	fiat-crypto@0.2.9
	foldhash@0.1.5
	generic-array@0.14.7
	hashbrown@0.15.5
	libc@0.2.189
	num-traits@0.2.19
	proc-macro2@1.0.107
	quote@1.0.47
	rustc_version@0.4.1
	semver@1.0.28
	sha2@0.10.9
	signature@2.2.0
	spin@0.9.9
	subtle@2.6.1
	syn@2.0.119
	typenum@1.20.1
	unicode-ident@1.0.27
	version_check@0.9.5
"

APFS_COMMIT="a4d8533f81ea04c6ae55e65c3e562220d8043294"
INSTALLER_COMMIT="861e11b842b0991bfe43575a67758ff7bb004398"

RUST_MIN_VER="1.90.0"
PYTHON_COMPAT=( python3_{12..14} )

inherit cargo optfeature python-single-r1 systemd

DESCRIPTION="Aurora Silicon APFS and boot stub upgrade tools for Apple Silicon Macs"
HOMEPAGE="
	https://github.com/aurora-silicon/apfs
	https://github.com/aurora-silicon/aurora-installer
"
SRC_URI="
	https://github.com/aurora-silicon/apfs/archive/${APFS_COMMIT}.tar.gz
		-> aurora-apfs-${APFS_COMMIT:0:12}.tar.gz
	https://github.com/aurora-silicon/aurora-installer/archive/${INSTALLER_COMMIT}.tar.gz
		-> aurora-installer-${INSTALLER_COMMIT:0:12}.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/apfs-${APFS_COMMIT}"

# apfs bundles lzfse (BSD) and Unicode data (Unicode-3.0).
LICENSE="|| ( GPL-2 MIT ) BSD Unicode-3.0"
# Dependent crate licenses
LICENSE+=" BSD MIT Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# aurora-stub runs these to inspect and repartition the stub container, set
# the startup volume and NVRAM, and fetch and check signed firmware.
RDEPEND="
	${PYTHON_DEPS}
	dev-libs/openssl
	net-misc/curl
	sys-apps/aurora-bless[bless,nvram]
	sys-apps/systemd
	sys-apps/util-linux
	sys-fs/e2fsprogs
"
BDEPEND="test? ( ${PYTHON_DEPS} )"

INSTALLER="${WORKDIR}/aurora-installer-${INSTALLER_COMMIT}"

QA_FLAGS_IGNORED="usr/bin/aurora-stub usr/bin/apfuse"

pkg_setup() {
	python-single-r1_pkg_setup
	rust_pkg_setup
}

src_compile() {
	cargo_src_compile --locked -p aurora-stub -p apfuse-cli
}

src_test() {
	cargo_src_test --locked -p apfuse-cli
	emake -C "${INSTALLER}/tools/upgrade" PYTHON="${EPYTHON}" check
}

src_install() {
	local bin="$(cargo_target_dir)"

	# What crates/aurora-stub/Makefile's install-beta installs.
	dobin "${bin}/aurora-stub" "${bin}/apfuse"
	systemd_dounit crates/aurora-stub/systemd/aurora-stub-finish.service
	insinto /usr/lib/systemd/system-preset
	newins - 85-aurora-upgrade.preset <<<"enable aurora-stub-finish.service"
	local keys=crates/aurora-stub/data/stage1-metadata
	insinto /usr/share/aurora-stub/keys/stage1-metadata
	doins "${keys}"/{root-ed25519.der,root-mldsa87.der,root-pins.sha384,beta.pub,beta-mldsa65.der}
	doins "${keys}"/beta-subkey-cert.{txt,root-ed25519.sig,root-mldsa87.sig}
	doins "${keys}"/revoked-subkeys.{txt,root-ed25519.sig,root-mldsa87.sig}
	insinto /etc/aurora
	doins "${keys}/channel"

	# What tools/upgrade/Makefile installs. aurora-upgrade imports
	# aurora_owner from its own directory. The Recovery helpers run in macOS
	# One True recoveryOS and keep their /bin/sh interpreters.
	local upgrade="${INSTALLER}/tools/upgrade"
	dobin "${upgrade}/aurora-upgrade"
	newbin "${upgrade}/aurora_esp_check.py" aurora-esp-check
	insinto /usr/bin
	doins "${upgrade}/aurora_owner.py"
	python_fix_shebang "${ED}"/usr/bin/{aurora-upgrade,aurora-esp-check}
	exeinto /usr/lib/aurora
	doexe "${upgrade}"/{aurora-stage1-enrol.sh,aurora-auth-pty.sh}

	newdoc "${upgrade}/README.md" README.aurora-upgrade.md
	dodoc docs/upgrade-stub.md README.md
}

pkg_postinst() {
	# The unit stays inert until an upgrade stages state, as in alarm-aurora.
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-stub-finish.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-stub-finish.service"
	fi

	optfeature "inspecting encrypted Linux roots during stub upgrades" sys-fs/cryptsetup
}
