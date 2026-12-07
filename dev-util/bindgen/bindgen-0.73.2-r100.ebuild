# Copyright 2023-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# ::gentoo's bindgen-0.73.2 with the two generic layout repairs Aurora's kernel
# needs (aurora-silicon/linux tools/aurora-bindgen): explicit alignment of
# defined zero-sized structs, and unnamed named-tag fields. The kernel's layout
# assertions reject bindings from an unpatched bindgen. Neither repair changes
# C structure storage. Keep in step with tools/aurora-bindgen/sources.json.

# aurora-silicon/linux commit the patches come from
AURORA_COMMIT="84734bd09c79f298a478c7483a1ba611621d6964"

CRATES=" "
inherit rust-toolchain cargo

DESCRIPTION="Automatically generate Rust FFI bindings to C and C++ libraries"
HOMEPAGE="https://rust-lang.github.io/rust-bindgen/"
AURORA_PATCHES="https://raw.githubusercontent.com/aurora-silicon/linux/${AURORA_COMMIT}/tools/aurora-bindgen/patches"
SRC_URI="https://github.com/rust-lang/rust-${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/gentoo-crate-dist/rust-${PN}/releases/download/v${PV}/rust-${P}-crates.tar.xz
	${AURORA_PATCHES}/0001-empty-alignment.patch
		-> ${P}-aurora-${AURORA_COMMIT:0:12}-0001-empty-alignment.patch
	${AURORA_PATCHES}/0002-anonymous-tag-members.patch
		-> ${P}-aurora-${AURORA_COMMIT:0:12}-0002-anonymous-tag-members.patch
"
S=${WORKDIR}/rust-${P}

LICENSE="BSD"
# Dependent crate licenses
LICENSE+=" Apache-2.0 BSD ISC MIT Unicode-3.0"
SLOT="0"
KEYWORDS="~arm64"

DEPEND="${RUST_DEPEND}"
RDEPEND="${DEPEND}
	llvm-core/clang:*
"

QA_FLAGS_IGNORED="usr/bin/bindgen"

PATCHES=(
	"${DISTDIR}/${P}-aurora-${AURORA_COMMIT:0:12}-0001-empty-alignment.patch"
	"${DISTDIR}/${P}-aurora-${AURORA_COMMIT:0:12}-0002-anonymous-tag-members.patch"
)

src_test () {
	# required by clang during tests
	local -x TARGET=$(rust_abi)

	cargo_src_test --bins --lib
}

src_install () {
	cargo_src_install --path "${S}/bindgen-cli"

	einstalldocs
}
