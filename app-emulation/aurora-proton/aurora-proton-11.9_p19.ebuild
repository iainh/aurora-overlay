# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# alarm-aurora's aurora-proton 11.9-19: replacements for GE-Proton11-9's
# native ARM64 build, which `steam` (games-util/aurora-steam-native) applies to
# a per-user copy of GE's release on its first start:
#   ntdll.so, ntdll.dll       the Unix and ARM64X halves of ntdll, built as a
#                             pair after GE's Wine and Staging preparation,
#                             with Aurora's SVE/SME signal-record guard and its
#                             ntdll patch stack (alert futex, adaptive spin,
#                             EL0 counter reads, yield backoff and others)
#   winepulse.so              with the 8-channel PulseAudio cap
#   win32u.so                 with the Vulkan VR extension NULL-getenv guard
#   libarm64ecfex, libwow64fex  FEX's Wine DLLs and Unix libraries from Aurora's
#                             fork, which translate the games' x86 code
#   d3d8, d3d9, d3d10core, d3d11, dxgi.dll  ARM64X DXVK at GE's commit with
#                             GE's patches and Aurora's two
#   d3d12.dll, d3d12core.dll  ARM64X vkd3d-proton with Aurora's Borealis patches
# GE's own files are not installed: each user's first start downloads the
# pinned release (about 620 MiB) and checks it against the manifest.
#
# The build runs alarm-aurora's scripts unchanged in a makepkg-shaped
# directory, ${WORKDIR}/src, whose files keep ALARM's names. verify-proton.py
# refuses a replacement whose exports, NEEDED libraries, GLIBC or GLIBCXX
# requirements or RPATH differ from GE's original.
#
# Aurora's vkd3d-proton needs Mesa with aurora-silicon/mesa#2922 (#2930 on
# rtb-1) for D3D12 games that use rasterizer ordered views; Mesa
# 27.0.0_pre20261223 has it. Vulkan games such as Red Dead Redemption 2 do
# not use vkd3d-proton.

ALARM_COMMIT="70498a3386a15dd04747a85aa72237ff85657368"
GE_VERSION="11-9"
GE_COMMIT="01bfbf67b35418fdd705f2be09e0bfb43eece24b"
WINE_COMMIT="981e2f0b9007fd70a6e0ed6119cb18f4164e26f9"
STAGING_COMMIT="6cc805ea57132eeaf44764e9213823c9b8d0d300"
FEX_COMMIT="aa9bc3c5009a4b69dda18cac7a321c9ff74aba97"
VKD3D_COMMIT="bfdb811c6d7ccd8c6151f19532654b063a6631f2"
DXVK_COMMIT="71ec7b5be6c517db39bcca4d38f38a63f6ddbc56"
# Aurora's Wine, DXVK and vkd3d-proton patches, the ntdll verifier and the
# DXVK cross file.
STEAM_NATIVE_COMMIT="44e93652cd067c9ba32f9c7c5479eaf88146ebf5"
# Newer steam-native trees lack the GE-Proton11-9 fast-wake patch and
# verifier, so only the yield backoff and its tests come from this one.
YIELD_COMMIT="2d597774ebbc07173ffeb28d6cefa33bab3654f1"
VULKAN_DOCS="v1.4.357"
LLVM_MINGW="20261117"
LLVM_MINGW_ARCHIVE="llvm-mingw-${LLVM_MINGW}-ucrt-ubuntu-22.04-aarch64.tar.xz"
# The tool directory name: Aurora-Proton<GE version>-<pkgrel>.<distribution>.
REVISION="Aurora-Proton${GE_VERSION}-${PV#*_p}.gentoo"

PYTHON_COMPAT=( python3_{12..15} )

inherit multiprocessing ninja-utils python-any-r1

# name repository commit path, as in the PKGBUILD.
FEX_BUNDLED=(
	"cpp-optparse Sonicadvance1/cpp-optparse 9f94388a339fcbb0bc95c17768eb786c85988f6e Source/Common/cpp-optparse"
	"drm-headers FEX-Emu/drm-headers 3e49836995c1dcb3df709440ad2f270b569c6a5f External/drm-headers"
	"jemalloc FEX-Emu/jemalloc 8436195ad5e1bc347d9b39743af3d29abee59f06 External/jemalloc_glibc"
	"range-v3 ericniebler/range-v3 ca1388fb9da8e69314dda222dc7b139ca84e092f External/range-v3"
	"rpmalloc FEX-Emu/rpmalloc ed227446afce6ff505b312bae1e10a3daaeeea39 External/rpmalloc"
	"Vulkan-Headers KhronosGroup/Vulkan-Headers ee2ec5fd83dafce291024683b50dc89219333076 External/Vulkan-Headers"
	"vixl FEX-Emu/vixl 6561d40650885ad24fbd0aa0cdb20ccb4808d444 External/vixl"
	"unordered_dense martinus/unordered_dense 3234af2c03549bc85656bfd3a86993bf1cd8aef1 External/unordered_dense"
	"fmt fmtlib/fmt c07e2aa4b130b4fd359a1c6455a5201b17af01fa External/fmt"
	"xxHash Cyan4973/xxHash e626a72bc2321cd320e953a0ccf1584cad60f363 External/xxhash"
)
VKD3D_BUNDLED=(
	"SPIRV-Headers KhronosGroup/SPIRV-Headers f88a2d766840fc825af1fc065977953ba1fa4a91 khronos/SPIRV-Headers"
	"Vulkan-Headers KhronosGroup/Vulkan-Headers ee2ec5fd83dafce291024683b50dc89219333076 khronos/Vulkan-Headers"
	"dxil-spirv HansKristian-Work/dxil-spirv a781dce9b5f2dd076f419d7f98dcc2dcf5f011d5 subprojects/dxil-spirv"
	"SPIRV-Headers KhronosGroup/SPIRV-Headers c63848ecf2200425511319fd8bf2c17b751e501e subprojects/dxil-spirv/third_party/spirv-headers"
	"dxbc-spirv doitsujin/dxbc-spirv d82d9eaa6cab5c7277a6839f328e1b4d2f146894 subprojects/dxil-spirv/subprojects/dxbc-spirv"
	"SPIRV-Headers KhronosGroup/SPIRV-Headers c8ad050fcb29e42a2f57d9f59e97488f465c436d subprojects/dxil-spirv/subprojects/dxbc-spirv/submodules/spirv_headers"
)
# Aurora's Borealis patch stack from aurora-steam-native (proton/vkd3d-*.patch),
# in order, then GE's own vkd3d-proton patches.
VKD3D_PATCHES=(
	borealis-queues mutable-null-types borealis-pass-continuations skip-wbi-markers desc-gather
	direct-fence-wait fence-worker-skip-observed-wait latency-critical-threads
	borealis-device-local-suballoc borealis-ssbo-32bit-bab borealis-push-cbv
	borealis-pass-continuation-subsets borealis-hoist-static-cbv borealis-copy-desc-vtables
	query-reset-hoist-readonly borealis-general-depth-stencil borealis-readback-transfer-dst
	rov-sample-interlock
)
GE_VKD3D_PATCHES=(
	0001-vkd3d-bound-present-waits-during-swapchain-drain.patch
)
# Aurora's ntdll patches from aurora-steam-native's proton/, in order, applied
# to the one tree both ntdll binaries are built from. Adaptive spin needs the
# alert futex.
NTDLL_PATCHES=(
	wine-arm64-alert-futex.patch
	wine-arm64-alert-adaptive-spin.patch
	wine-arm64-slim-syscall-dispatcher.patch
	wine-ntdll-virtual-query-seqlock.patch
	wine-uninterrupted-section-abort.patch
	wine-arm64-el0-qpc.patch
	ge-proton11-9/wine-arm64-futex-queue-fast-wake.patch
	wine-ntdll-unwind-seqlock-cache.patch
	wine-arm64-yield-spin-backoff.patch
)
# GE-Proton11-9's DXVK gitlink and its Windows build dependencies. Its
# dxbc-spirv shares the SPIRV-Headers archive vkd3d-proton pins.
DXVK_BUNDLED=(
	"Vulkan-Headers KhronosGroup/Vulkan-Headers 6802bb4733b63ed5efd3adb308a6c885ef180ea1 include/vulkan"
	"SPIRV-Headers KhronosGroup/SPIRV-Headers 04f10f650d514df88b76d25e83db360142c7b174 include/spirv"
	"libdisplay-info doitsujin/libdisplay-info 275e6459c7ab1ddd4b125f28d0440716e4888078 subprojects/libdisplay-info"
	"dxbc-spirv doitsujin/dxbc-spirv ecb8308fe03fcad695a6ebdacbef6e7f61e77484 subprojects/dxbc-spirv"
	"SPIRV-Headers KhronosGroup/SPIRV-Headers c8ad050fcb29e42a2f57d9f59e97488f465c436d subprojects/dxbc-spirv/submodules/spirv_headers"
)
# GE's DXVK patches in patches/protonprep-valve-staging.sh order, then
# Aurora's (proton/dxvk-*.patch).
GE_DXVK_PATCHES=(
	layered-overlay-dxvk.patch
	dxvk-preserve-swapchain-on-acquire-backpressure.patch
	dxgi-defer-initial-fullscreen-for-probe-swapchains.patch
	dxgi-follow-d3d12-fullscreen-client-resizes.patch
	dxgi-keep-fullscreen-on-focus-loss.patch
	black-desert-keep-fullscreen-on-focus-loss.patch
	assassins-creed-keep-fullscreen-on-focus-loss.patch
	dxgi-respect-output-hdr-state.patch
	dxgi-auto-detect-hdr.patch
	starcraft2-disable-constant-buffer-streaming.patch
)
DXVK_PATCHES=( event-query-routing storage-oom )
DXVK_DLLS=( d3d8.dll d3d9.dll d3d10core.dll d3d11.dll dxgi.dll )

DESCRIPTION="Native ARM64 GE-Proton with Aurora's Wine, FEX, DXVK and vkd3d-proton fixes"
HOMEPAGE="https://github.com/aurora-silicon/alarm-aurora/tree/main/packages/aurora-proton"

# "URL distfile name-in-${WORKDIR}/src": the last is the PKGBUILD's file name,
# which the scripts and the installed manifest use.
SOURCES=(
	"https://github.com/GloriousEggroll/proton-ge-custom/releases/download/GE-Proton${GE_VERSION}/GE-Proton${GE_VERSION}-aarch64.tar.gz GE-Proton${GE_VERSION}-aarch64.tar.gz GE-Proton${GE_VERSION}-aarch64.tar.gz"
	"https://github.com/GloriousEggroll/proton-ge-custom/archive/refs/tags/GE-Proton${GE_VERSION}.tar.gz GE-Proton${GE_VERSION}-src.tar.gz GE-Proton${GE_VERSION}.tar.gz"
	"https://github.com/ValveSoftware/wine/archive/${WINE_COMMIT}.tar.gz valve-wine-${WINE_COMMIT:0:12}.tar.gz ${WINE_COMMIT}.tar.gz"
	"https://github.com/wine-staging/wine-staging/archive/${STAGING_COMMIT}.tar.gz wine-staging-${STAGING_COMMIT:0:12}.tar.gz ${STAGING_COMMIT}.tar.gz"
	"https://raw.githubusercontent.com/KhronosGroup/Vulkan-Docs/${VULKAN_DOCS}/xml/vk.xml vulkan-docs-${VULKAN_DOCS}-vk.xml vk.xml"
	"https://raw.githubusercontent.com/KhronosGroup/Vulkan-Docs/${VULKAN_DOCS}/xml/video.xml vulkan-docs-${VULKAN_DOCS}-video.xml video.xml"
	"https://github.com/mstorsjo/llvm-mingw/releases/download/${LLVM_MINGW}/${LLVM_MINGW_ARCHIVE} ${LLVM_MINGW_ARCHIVE} ${LLVM_MINGW_ARCHIVE}"
	"https://codeload.github.com/aurora-silicon/fex/tar.gz/${FEX_COMMIT} fex-${FEX_COMMIT}.tar.gz fex-${FEX_COMMIT}.tar.gz"
	"https://codeload.github.com/HansKristian-Work/vkd3d-proton/tar.gz/${VKD3D_COMMIT} vkd3d-proton-${VKD3D_COMMIT}.tar.gz vkd3d-proton-${VKD3D_COMMIT}.tar.gz"
	"https://github.com/aurora-silicon/aurora-steam-native/archive/${STEAM_NATIVE_COMMIT}.tar.gz aurora-steam-native-${STEAM_NATIVE_COMMIT:0:12}.tar.gz aurora-steam-native-${STEAM_NATIVE_COMMIT}.tar.gz"
	"https://github.com/aurora-silicon/aurora-steam-native/archive/${YIELD_COMMIT}.tar.gz aurora-steam-native-${YIELD_COMMIT:0:12}.tar.gz aurora-steam-native-${YIELD_COMMIT}.tar.gz"
	"https://codeload.github.com/doitsujin/dxvk/tar.gz/${DXVK_COMMIT} dxvk-${DXVK_COMMIT}.tar.gz dxvk-${DXVK_COMMIT}.tar.gz"
)
# Global scope splits with word splitting, not read <<<: metadata generation
# runs without a writable TMPDIR for here-strings.
for _b in "${FEX_BUNDLED[@]}" "${VKD3D_BUNDLED[@]}" "${DXVK_BUNDLED[@]}"; do
	_f=( ${_b} )
	_s="https://codeload.github.com/${_f[1]}/tar.gz/${_f[2]} ${_f[0]}-${_f[2]}.tar.gz ${_f[0]}-${_f[2]}.tar.gz"
	[[ " ${SOURCES[*]} " == *" ${_s} "* ]] || SOURCES+=( "${_s}" )
done
SRC_URI="
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
for _s in "${SOURCES[@]}"; do
	_f=( ${_s} )
	if [[ ${_f[0]##*/} == "${_f[1]}" ]]; then
		SRC_URI+=" ${_f[0]}"
	else
		SRC_URI+=" ${_f[0]} -> ${_f[1]}"
	fi
done
unset _b _f _s

S="${WORKDIR}/src"

# Shipped: Wine's ntdll.so, ntdll.dll, winepulse.so and win32u.so
# (LGPL-2.1+), the FEX Wine libraries, DXVK's DLLs (ZLIB, with
# libdisplay-info and dxbc-spirv, MIT), vkd3d-proton's DLLs (LGPL-2.1+, with
# dxil-spirv and dxbc-spirv, MIT) and alarm-aurora's preparation scripts (MIT).
LICENSE="ZLIB LGPL-2.1+ MIT Apache-2.0 Boost-1.0 BSD GPL-2"
SLOT="0"
KEYWORDS="~arm64"
# The replacements must keep the bytes verify-proton.py checked.
RESTRICT="strip"

# win32u.so is configured with FreeType, Fontconfig, D-Bus, EGL and Vulkan,
# which it opens at run time by soname, as GE's does.
DEPEND="
	media-libs/alsa-lib
	media-libs/fontconfig
	media-libs/freetype
	media-libs/libglvnd
	media-libs/libpulse
	media-libs/vulkan-loader
	sys-apps/dbus
	virtual/libudev
"
# prepare-proton.py runs under games-util/aurora-steam-native's Python.
RDEPEND="
	${DEPEND}
	app-misc/ca-certificates
	sys-apps/coreutils
"
BDEPEND="
	app-alternatives/lex
	app-alternatives/ninja
	app-alternatives/yacc
	dev-build/autoconf
	dev-build/cmake
	dev-build/meson
	dev-lang/perl
	${PYTHON_DEPS}
	dev-util/glslang
	dev-util/patchelf
	llvm-core/clang
	llvm-core/lld
	llvm-core/llvm
	sys-devel/binutils
	sys-devel/gcc
	virtual/pkgconfig
"

QA_PREBUILT="usr/share/aurora-proton/${REVISION}/*"

src_unpack() {
	local s u d n
	mkdir "${S}" || die
	for s in "${SOURCES[@]}"; do
		read -r u d n <<<"${s}"
		ln -s "${DISTDIR}/${d}" "${S}/${n}" || die
	done
	# The build scripts, patches and manifest writer.
	tar -xzf "${DISTDIR}/alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz" -C "${WORKDIR}" \
		"alarm-aurora-${ALARM_COMMIT}/packages/aurora-proton" || die
	cp "${WORKDIR}/alarm-aurora-${ALARM_COMMIT}"/packages/aurora-proton/* "${S}" || die
}

src_prepare() {
	default
	local b n r c p patch
	mkdir bundle fex-src llvm-mingw vkd3d-src steam-native || die
	tar -xf "GE-Proton${GE_VERSION}-aarch64.tar.gz" -C bundle --strip-components=1 || die
	tar -xf "fex-${FEX_COMMIT}.tar.gz" -C fex-src --strip-components=1 || die
	for b in "${FEX_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		mkdir -p "fex-src/${p}" || die
		tar -xzf "${n}-${c}.tar.gz" --strip-components=1 -C "fex-src/${p}" || die
	done
	tar -xf "${LLVM_MINGW_ARCHIVE}" -C llvm-mingw --strip-components=1 || die

	tar -xzf "vkd3d-proton-${VKD3D_COMMIT}.tar.gz" -C vkd3d-src --strip-components=1 || die
	for b in "${VKD3D_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		mkdir -p "vkd3d-src/${p}" || die
		tar -xzf "${n}-${c}.tar.gz" --strip-components=1 -C "vkd3d-src/${p}" || die
	done
	tar -xzf "aurora-steam-native-${STEAM_NATIVE_COMMIT}.tar.gz" -C steam-native \
		--strip-components=1 || die
	tar -xzf "aurora-steam-native-${YIELD_COMMIT}.tar.gz" -C steam-native --strip-components=1 \
		"aurora-steam-native-${YIELD_COMMIT}/proton/"{wine-arm64-yield-spin-backoff.patch,test-yield-spin-backoff.sh,yield-spin-backoff-test.c} ||
		die
	for patch in "${VKD3D_PATCHES[@]}"; do
		patch -d vkd3d-src -Np1 -F0 --no-backup-if-mismatch \
			< "steam-native/proton/vkd3d-${patch}.patch" || die
	done
	for patch in "${GE_VKD3D_PATCHES[@]}"; do
		tar -xzOf "GE-Proton${GE_VERSION}.tar.gz" \
			"proton-ge-custom-GE-Proton${GE_VERSION}/patches/vkd3d-proton/${patch}" \
			| patch -d vkd3d-src -Np1 -F0 --no-backup-if-mismatch || die
	done

	# The PKGBUILD's _prepare_dxvk.
	mkdir dxvk-src ge-dxvk-patches || die
	tar -xzf "dxvk-${DXVK_COMMIT}.tar.gz" -C dxvk-src --strip-components=1 || die
	for b in "${DXVK_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		mkdir -p "dxvk-src/${p}" || die
		tar -xzf "${n}-${c}.tar.gz" --strip-components=1 -C "dxvk-src/${p}" || die
	done
	tar -xzf "GE-Proton${GE_VERSION}.tar.gz" -C ge-dxvk-patches --strip-components=3 \
		"proton-ge-custom-GE-Proton${GE_VERSION}/patches/dxvk" || die
	for patch in "${GE_DXVK_PATCHES[@]}"; do
		patch -d dxvk-src -Np1 -F0 --no-backup-if-mismatch < "ge-dxvk-patches/${patch}" || die
	done
	for patch in "${DXVK_PATCHES[@]}"; do
		patch -d dxvk-src -Np1 -F0 --no-backup-if-mismatch \
			< "steam-native/proton/dxvk-${patch}.patch" || die
	done
	sed -i "s/@VCS_TAG@/${DXVK_COMMIT:0:15}-aurora/" dxvk-src/version.h.in || die
}

# verify-proton.py with llvm-mingw's tools first on PATH.
aurora_verify() {
	PATH="${S}/llvm-mingw/bin:${PATH}" "${EPYTHON}" "${S}/verify-proton.py" "$@" ||
		die "verify-proton.py $* refused the build"
}

src_compile() {
	# Wine's and FEX's ABI must match GE's libraries, so the scripts use
	# their own flags, as the PKGBUILD's options=(!buildflags !lto) does.
	unset CFLAGS CXXFLAGS CPPFLAGS LDFLAGS
	export AURORA_BUILD_JOBS=$(makeopts_jobs)

	# llvm-mingw cross-compiles ntdll.dll's ARM64X halves.
	PATH="${S}/llvm-mingw/bin:${PATH}" bash build-ntdll.sh "${S}/ntdll-build" \
		"${WINE_COMMIT}.tar.gz" "GE-Proton${GE_VERSION}.tar.gz" \
		"${STAGING_COMMIT}.tar.gz" e813ca5771658b00875924ab88d525322e50d39f.patch \
		vk.xml video.xml wine-sve-guard.patch wine-pulse-cap-8ch.patch \
		"${S}/steam-native/proton" "${NTDLL_PATCHES[@]}" ||
		die "building ntdll failed"
	local ge=bundle/files/lib/wine dlls=ntdll-build/ge/wine/build/dlls soname
	# The PKGBUILD's _verify_ntdll: both halves.
	aurora_verify "${ge}/aarch64-unix/ntdll.so" "${dlls}/ntdll/ntdll.so"
	PATH="${S}/llvm-mingw/bin:${PATH}" "${EPYTHON}" steam-native/proton/ge-proton11-9/verify-ntdll.py \
		"${ge}/aarch64-windows/ntdll.dll" "${dlls}/ntdll/aarch64-windows/ntdll.dll" ||
		die "verify-ntdll.py refused ntdll.dll"
	aurora_verify "${ge}/aarch64-unix/winepulse.so" "${dlls}/winepulse.drv/winepulse.so"
	aurora_verify "${ge}/aarch64-unix/win32u.so" "${dlls}/win32u/win32u.so"
	for soname in libfreetype.so.6 libfontconfig.so.1 libdbus-1.so.3 libEGL.so.1 \
			libvulkan.so.1 liblsteamclient_overlay_bridge.so.1; do
		grep -aFq "${soname}" "${dlls}/win32u/win32u.so" || die "win32u.so does not open ${soname}"
	done

	bash build-fex-wine.sh "${S}/fex-wine-build" "${S}/fex-src" "${FEX_COMMIT}" \
		"${S}/llvm-mingw" || die "building the FEX Wine libraries failed"
	aurora_verify --fex-wine bundle/files/lib/wine fex-wine-build/install/usr/lib/wine

	PATH="${S}/llvm-mingw/bin:${PATH}" meson setup vkd3d-build vkd3d-src \
		--cross-file vkd3d-src/build-arm64x.txt --buildtype release --strip \
		-Db_ndebug=true -Denable_tests=false || die
	PATH="${S}/llvm-mingw/bin:${PATH}" eninja -C vkd3d-build
	mkdir vkd3d-out || die
	cp vkd3d-build/libs/d3d12/d3d12.dll vkd3d-build/libs/d3d12core/d3d12core.dll \
		vkd3d-out/ || die
	aurora_verify --vkd3d bundle/files/lib/wine/aarch64-windows \
		bundle/files/lib/wine/vkd3d-proton/aarch64-windows vkd3d-out

	PATH="${S}/llvm-mingw/bin:${PATH}" meson setup dxvk-build dxvk-src \
		--cross-file steam-native/tests/dxvk-arm64x.txt --buildtype release \
		--wrap-mode=nodownload -Db_ndebug=true --strip --prefix="${S}/dxvk-out" --bindir=. ||
		die
	PATH="${S}/llvm-mingw/bin:${PATH}" meson install -C dxvk-build || die
	aurora_verify --dxvk bundle/files/lib/wine/aarch64-windows \
		bundle/files/lib/wine/dxvk/aarch64-windows dxvk-out

	# arm64x.json, the import thunk table prepare-proton.py applies; the
	# rebuilt ntdll.dll must need none.
	aurora_verify --arm64x --ntdll "${dlls}/ntdll/aarch64-windows/ntdll.dll" \
		bundle/files/lib/wine/aarch64-windows arm64x.json
}

src_test() {
	bash steam-native/proton/test-yield-spin-backoff.sh ntdll-build/ge/wine ||
		die "the yield backoff test failed"
	grep -aFq 'Failed to allocate buffer storage' dxvk-out/d3d11.dll ||
		die "d3d11.dll lacks the storage OOM patch"
	grep -aq 'Running rasterizer ordered views with sample interlock' vkd3d-out/d3d12core.dll ||
		die "d3d12core.dll lacks the ROV patch"
	[[ -x bundle/proton && -f bundle/LICENSE && -f bundle/LICENSE.OFL ]] ||
		die "unexpected GE release layout"
}

src_install() {
	local tool=/usr/share/aurora-proton/${REVISION}
	local wine=ntdll-build/ge/wine/build/dlls fex=fex-wine-build/install/usr/lib/wine
	exeinto "${tool}"
	doexe "${wine}/ntdll/ntdll.so" "${wine}/ntdll/aarch64-windows/ntdll.dll" \
		"${wine}/winepulse.drv/winepulse.so" "${wine}/win32u/win32u.so" prepare-proton.py
	exeinto "${tool}/fex/aarch64-unix"
	doexe "${fex}"/aarch64-unix/{libarm64ecfex,libwow64fex}.so
	exeinto "${tool}/fex/aarch64-windows"
	doexe "${fex}"/aarch64-windows/{libarm64ecfex,libwow64fex}.dll
	exeinto "${tool}/vkd3d-proton/aarch64-windows"
	doexe vkd3d-out/d3d12.dll vkd3d-out/d3d12core.dll
	exeinto "${tool}/dxvk/aarch64-windows"
	doexe "${DXVK_DLLS[@]/#/dxvk-out/}"
	insinto "${tool}"
	doins arm64x.py

	# The PKGBUILD's manifest writer, run as package() runs it: it records
	# each replacement's digest and every build input's.
	sed -n "/^ *python - \"\$destination\"/,/^PY\$/{//!p}" PKGBUILD > write-manifest.py || die
	[[ -s write-manifest.py ]] || die "no manifest writer in the PKGBUILD"
	local b n r c p
	local vkd3d_inputs=( "vkd3d-proton-${VKD3D_COMMIT}.tar.gz"
		"aurora-steam-native-${STEAM_NATIVE_COMMIT}.tar.gz" )
	for b in "${VKD3D_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		[[ " ${vkd3d_inputs[*]} " == *" ${n}-${c}.tar.gz "* ]] ||
			vkd3d_inputs+=( "${n}-${c}.tar.gz" )
	done
	# DXVK's archives that no other source list has.
	local dxvk_inputs=( "dxvk-${DXVK_COMMIT}.tar.gz" ) others=" "
	for b in "${FEX_BUNDLED[@]}" "${VKD3D_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		others+="${n}-${c}.tar.gz "
	done
	for b in "${DXVK_BUNDLED[@]}"; do
		read -r n r c p <<<"${b}"
		[[ ${others} == *" ${n}-${c}.tar.gz "* || " ${dxvk_inputs[*]} " == *" ${n}-${c}.tar.gz "* ]] ||
			dxvk_inputs+=( "${n}-${c}.tar.gz" )
	done
	YIELD_COMMIT=${YIELD_COMMIT} YIELD_ARCHIVE="aurora-steam-native-${YIELD_COMMIT}.tar.gz" \
	NTDLL_PATCHES="${NTDLL_PATCHES[*]}" \
	DXVK_COMMIT=${DXVK_COMMIT} DXVK_DLLS="${DXVK_DLLS[*]}" DXVK_INPUTS="${dxvk_inputs[*]}" \
	DXVK_PATCHES="${DXVK_PATCHES[*]}" GE_DXVK_PATCHES="${GE_DXVK_PATCHES[*]}" \
	VKD3D_COMMIT=${VKD3D_COMMIT} STEAM_NATIVE_COMMIT=${STEAM_NATIVE_COMMIT} \
	VKD3D_PATCHES="${VKD3D_PATCHES[*]}" VKD3D_INPUTS="${vkd3d_inputs[*]}" \
	GE_VKD3D_PATCHES="${GE_VKD3D_PATCHES[*]}" \
		"${EPYTHON}" write-manifest.py "${ED}${tool}" "${S}/GE-Proton${GE_VERSION}-aarch64.tar.gz" \
		"${FEX_COMMIT}" "${LLVM_MINGW_ARCHIVE}" "${FEX_BUNDLED[@]}" || die

	dosym "${REVISION}" /usr/share/aurora-proton/current

	docinto licenses
	newdoc bundle/LICENSE GE-Proton-LICENSE
	newdoc bundle/LICENSE.OFL GE-Proton-LICENSE.OFL
	newdoc fex-src/LICENSE FEX-LICENSE
	newdoc dxvk-src/LICENSE DXVK-LICENSE
	newdoc dxvk-src/subprojects/libdisplay-info/LICENSE libdisplay-info-LICENSE
	newdoc dxvk-src/subprojects/dxbc-spirv/LICENSE dxvk-dxbc-spirv-LICENSE
	newdoc vkd3d-src/LICENSE vkd3d-proton-LICENSE
	newdoc vkd3d-src/subprojects/dxil-spirv/LICENSE.MIT dxil-spirv-LICENSE.MIT
	newdoc vkd3d-src/subprojects/dxil-spirv/subprojects/dxbc-spirv/LICENSE dxbc-spirv-LICENSE
	docinto .
	dodoc README.md wine-sve-guard.patch wine-pulse-cap-8ch.patch \
		steam-native/proton/wine-win32u-vulkan-vr-ext-null-guard.patch
}

pkg_postinst() {
	elog "steam prepares a writable Aurora-Proton11-9 for each user on its next start"
	elog "(about 620 MiB download, 2 GiB on disk). Select Aurora-Proton11-9 in a"
	elog "game's Compatibility settings."
}
