# Copyright 2023-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# mesa_clc, vtn_bindgen2 and asahi_clc from Aurora Silicon's Mesa fork, for
# media-libs/mesa from the same snapshot (it depends on ~mesa_clc-${PV}, and
# builds aurora with -Dmesa-clc=system -Dprecomp-compiler=system). Based on
# ::gentoo's mesa_clc-26.3.1 ebuild; only the source differs (no live branch).
#
# Pin: alarm-aurora sources.json "mesa-aurora" (alarm-aurora commit
# be012da2ee6d), matched to the DRM UAPI of the pinned Aurora kernel. The
# fork builds asahi_clc under src/aurora with -Dtools=aurora.

MESA_COMMIT="2ab6c2b1292d69f125be17f0acb40b463ee45077"

LLVM_COMPAT=( {18..23} )
PYTHON_COMPAT=( python3_{12..15} )

inherit llvm-r2 meson python-any-r1

DESCRIPTION="mesa_clc tool used for building OpenCL C to SPIR-V (Aurora Silicon fork)"
HOMEPAGE="
	https://github.com/aurora-silicon/mesa
	https://mesa3d.org/
"
SRC_URI="
	https://github.com/aurora-silicon/mesa/archive/${MESA_COMMIT}.tar.gz
		-> mesa-${PV}.tar.gz
"
S="${WORKDIR}/mesa-${MESA_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"

VIDEO_CARDS="asahi panfrost"
for card in ${VIDEO_CARDS}; do
	IUSE_VIDEO_CARDS+=" video_cards_${card}"
done
IUSE="${IUSE_VIDEO_CARDS} debug"

RDEPEND="
	dev-util/spirv-tools
	$(llvm_gen_dep '
		dev-util/spirv-llvm-translator:${LLVM_SLOT}
		llvm-core/clang:${LLVM_SLOT}=
		llvm-core/llvm:${LLVM_SLOT}=
		=llvm-runtimes/libclc-${LLVM_SLOT}*
	')
"
DEPEND="${RDEPEND}
	dev-libs/expat
	>=virtual/zlib-1.2.8:=
	x11-libs/libdrm
"
BDEPEND="
	${PYTHON_DEPS}
	$(python_gen_any_dep "
		>=dev-python/mako-0.8.0[\${PYTHON_USEDEP}]
		dev-python/packaging[\${PYTHON_USEDEP}]
		dev-python/pyyaml[\${PYTHON_USEDEP}]
	")
	virtual/pkgconfig
"

python_check_deps() {
	python_has_version -b ">=dev-python/mako-0.8.0[${PYTHON_USEDEP}]" &&
	python_has_version -b "dev-python/packaging[${PYTHON_USEDEP}]" &&
	python_has_version -b "dev-python/pyyaml[${PYTHON_USEDEP}]" || return 1
}

pkg_setup() {
	llvm-r2_pkg_setup
	python-any-r1_pkg_setup
}

src_configure() {
	tools_enable video_cards_asahi aurora
	tools_enable video_cards_panfrost panfrost

	tools_list() {
		local tools="$(sort -u <<< "${1// /$'\n'}")"
		echo "${tools//$'\n'/,}"
	}

	PKG_CONFIG_PATH="$(get_llvm_prefix)/$(get_libdir)/pkgconfig"

	use debug && EMESON_BUILDTYPE=debug

	local emesonargs=(
		-Dallow-broken-lto=true
		-Dllvm=enabled
		-Dshared-llvm=enabled
		-Dmesa-clc=enabled
		-Dinstall-mesa-clc=true
		-Dprecomp-compiler=enabled
		-Dinstall-precomp-compiler=true
		-Dtools=$(tools_list "${TOOLS[*]}")

		-Dgallium-drivers=''
		-Dvulkan-drivers=''

		# Set platforms empty to avoid the default "auto" setting. If
		# platforms is empty meson.build will add surfaceless.
		-Dplatforms=''

		-Dglx=disabled
		-Dlibunwind=disabled
		-Dzstd=disabled

		-Db_ndebug=$(usex debug false true)
	)

	meson_src_configure
}

src_install() {
	dobin "${BUILD_DIR}"/src/compiler/clc/mesa_clc
	dobin "${BUILD_DIR}"/src/compiler/spirv/vtn_bindgen2
	use video_cards_asahi && dobin "${BUILD_DIR}"/src/aurora/clc/asahi_clc
	use video_cards_panfrost && dobin "${BUILD_DIR}"/src/panfrost/clc/panfrost_compile
}

# $1 - VIDEO_CARDS flag (check skipped for "--")
# other args - names of tools to enable
tools_enable() {
	if [[ $1 == -- ]] || use $1; then
		shift
		TOOLS+=("$@")
	fi
}
