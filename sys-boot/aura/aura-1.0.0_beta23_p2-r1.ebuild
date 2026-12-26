# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's fork of m1n1. This package builds the ESP Stage 2. Stage 1 is
# enrolled once by the Aurora installer and never changes on a package update;
# the published release's binaries are installed as they are, for installer
# images (aurora-platform's finalize-image), so they match its signed digests.
# Pinned with sys-kernel/aurora-kernel (alarm-aurora sources.json).

CRATES="
	bitflags@2.13.0
	block-buffer@0.10.4
	cfg-if@1.0.5
	cpufeatures@0.2.17
	crypto-common@0.1.7
	digest@0.10.7
	ed25519-compact@2.6.1
	generic-array@0.14.7
	libc@0.2.191
	log@0.4.33
	sha1_smol@1.0.1
	sha2@0.10.9
	typenum@1.20.1
	uuid@1.23.4
	version_check@0.9.5
"

declare -A GIT_CRATES=(
	[fatfs]='https://github.com/aurora-silicon/fatfs;7d505fbfa37a945af5549517f47c1d2e87a8333e;fatfs-%commit%'
)

RUST_MIN_VER="1.99.0"
# aura is a bare-metal image: it needs the aarch64-unknown-none-softfloat std.
RUST_REQ_USE="rust_sysroots_aarch64_unknown_none"
# The ESP Stage 2 build packs its log strings with tools/pack_logs.py.
PYTHON_COMPAT=( python3_{12..14} )

inherit cargo python-any-r1

# 1.0.0_beta23_p2 -> 1.0.0b23.2
MY_PV=${PV/_beta/b}
MY_PV=${MY_PV/_p/.}
# The Stage 1 release (alarm-aurora sources.json, aura-stage1-release).
STAGE1_PV="1.0.0b23"

DESCRIPTION="Aurora Silicon bootloader for Apple Silicon Macs (m1n1 fork)"
HOMEPAGE="https://github.com/aurora-silicon/aura"
SRC_URI="
	https://github.com/aurora-silicon/aura/archive/refs/tags/v${MY_PV}.tar.gz -> ${P}.tar.gz
	https://github.com/aurora-silicon/aura/releases/download/v${STAGE1_PV}/aura-${STAGE1_PV}-stage1.zip
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/${PN}-${MY_PV}"

LICENSE="MIT GPL-2"
# Dependent crate licenses
LICENSE+=" Apache-2.0 MIT"
SLOT="0"
KEYWORDS="~arm64"
RESTRICT="strip"

BDEPEND="
	${PYTHON_DEPS}
	app-arch/unzip
	llvm-core/clang
	llvm-core/lld
	llvm-core/llvm
"
RDEPEND="
	!sys-boot/m1n1
	!sys-boot/m1n1-bin
	>=sys-apps/aurora-scripts-20261023_p24
	>=sys-boot/u-boot-aurora-2026.07_p15
"

QA_PREBUILT="usr/lib/aurora-boot/aura.bin usr/share/aura/stage1/*"

pkg_setup() {
	python-any-r1_pkg_setup
	rust_pkg_setup
}

src_prepare() {
	local target="$(rustc --print sysroot)/lib/rustlib/aarch64-unknown-none-softfloat"
	if [[ ! -d ${target} ]]; then
		eerror "The aarch64-unknown-none-softfloat Rust target is not installed."
		eerror "Enable RUST_SYSROOTS=\"aarch64_unknown_none\" for dev-lang/rust or rust-bin."
		die "missing Rust target aarch64-unknown-none-softfloat"
	fi

	# A monitor-free aura moves the kernel into the CTXR window (aura#77); the
	# marker below tells update-aura to write boot-ctxr.bin on Mach-O Macs.
	[[ -f src/ctxr_exec.c ]] || die "this aura has a monitor; drop the monitor-free marker"

	default
}

src_compile() {
	# Same version tag as Aurora's builds (aura's version.sh), which the
	# Stage 2 downgrade check compares against the running aura.
	emake \
		AURA_VERSION_TAG="${MY_PV}" \
		ARCH="${CHOST}" \
		USE_CLANG=1 \
		RELEASE=1 \
		CHAINLOADING=1 \
		ESP_STAGE2=1 \
		BUILTIN_LOGO=aurora
}

src_install() {
	insinto /usr/lib/aurora-boot
	doins build/aura.bin
	# Aurora keeps the old paths until 2027-02-28 for updaters that read them.
	dosym ../aurora-boot/aura.bin /usr/lib/asahi-boot/m1n1.bin

	insinto /usr/share/aura
	newins - monitor-free < /dev/null
	# The release zip unpacks straight into WORKDIR. The installer starts M4
	# and later Macs with the Mach-O form.
	insinto /usr/share/aura/stage1
	newins "${WORKDIR}/aura.bin" aura-raw.bin
	doins "${WORKDIR}/aura-boot.macho"

	dodoc README.md
}

pkg_postinst() {
	if [[ -z ${ROOT} && -x /usr/bin/update-aura ]]; then
		/usr/bin/update-aura ||
			ewarn "update-aura kept the previous Stage 2; see its message above"
	else
		elog "Run update-aura to stage this aura in the ESP Stage 2."
	fi
}
