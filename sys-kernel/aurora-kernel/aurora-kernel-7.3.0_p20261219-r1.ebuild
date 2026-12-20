# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora Silicon's kernel for Apple Silicon Macs, configured as Aurora's
# Arch Linux ARM package (alarm-aurora packages/linux-aurora) configures it.
#
# Pins come from alarm-aurora's sources.json (Testing channel). Bump AURORA_COMMIT,
# ALARM_COMMIT and the version date together with sys-boot/aura and
# sys-boot/u-boot-aurora: the kernel's device trees, aura and U-Boot are
# released as a set.

# aurora-silicon/linux rtb-1
AURORA_COMMIT="eaa4888ea110be7d054c0d8c04de44b90971fc0d"
# aurora-silicon/alarm-aurora: the resolved distribution config and its validator
ALARM_COMMIT="3f23a485ec6ebd585761db7bd93c22726cc3fc4f"
# The DT ABI generation this kernel's trees use (alarm-aurora linux-aurora/dtb-abi).
# update-aura refuses newer-generation trees while an older-generation kernel
# is still installed.
AURORA_DTB_ABI=1

# Aurora builds with current stable Rust; the kernel's own minimum
# (scripts/min-tool-version.sh) is 1.85.0.
RUST_MIN_VER="1.85.0"
RUST_REQ_USE="rust-src,rustfmt"
# Build with one LLVM (23) for clang, lld, libclang (bindgen) and rustc:
# RUST_NEEDS_LLVM limits Rust to the releases built on it.
LLVM_COMPAT=( 23 )
RUST_NEEDS_LLVM=1

inherit kernel-build llvm-r2 rust

DESCRIPTION="Linux kernel for Apple Silicon Macs from Aurora Silicon"
HOMEPAGE="
	https://aurorasilicon.org/
	https://github.com/aurora-silicon/linux
"
ALARM_RAW="https://raw.githubusercontent.com/aurora-silicon/alarm-aurora/${ALARM_COMMIT}/packages/linux-aurora"
SRC_URI="
	https://github.com/aurora-silicon/linux/archive/${AURORA_COMMIT}.tar.gz
		-> aurora-linux-${AURORA_COMMIT}.tar.gz
	${ALARM_RAW}/config -> aurora-linux-config-${ALARM_COMMIT:0:12}
	${ALARM_RAW}/validate-config.py -> aurora-linux-validate-config-${ALARM_COMMIT:0:12}.py
"
S="${WORKDIR}/linux-${AURORA_COMMIT}"

LICENSE="GPL-2"
SLOT="${PV}"
KEYWORDS="~arm64"
# kernel-build_src_install reads it: keep vmlinux with debug info.
IUSE="debug"
# The kernel's Rust bindings need bindgen with Aurora's two layout repairs
# (tools/aurora-bindgen/patches); unpatched output fails the layout assertions.
BDEPEND="
	>=dev-util/bindgen-0.73.2-r100
	<dev-util/bindgen-0.73.3
	$(llvm_gen_dep '
		llvm-core/clang:${LLVM_SLOT}
		llvm-core/lld:${LLVM_SLOT}
		llvm-core/llvm:${LLVM_SLOT}
	')
	dev-util/pahole
"
RDEPEND="
	>=sys-boot/aura-1.0.0_beta19
	sys-boot/u-boot-aurora
	sys-apps/aurora-scripts
"
PDEPEND="
	>=virtual/dist-kernel-${PV}
"

QA_FLAGS_IGNORED="
	usr/src/linux-.*/scripts/gcc-plugins/.*.so
	usr/src/linux-.*/vmlinux
"

src_unpack() {
	unpack "aurora-linux-${AURORA_COMMIT}.tar.gz"
	cp "${DISTDIR}/aurora-linux-config-${ALARM_COMMIT:0:12}" "${WORKDIR}/aurora.config" || die
	cp "${DISTDIR}/aurora-linux-validate-config-${ALARM_COMMIT:0:12}.py" \
		"${WORKDIR}/validate-config.py" || die
}

pkg_pretend() {
	# update-aura (bootchain_arch.py) reads /usr/lib/modules/<release>/.
	if [[ ${MERGE_TYPE} != buildonly && ! -L ${EROOT}/lib ]]; then
		eerror "This kernel needs a merged-usr system: update-aura finds kernels"
		eerror "and their device trees under /usr/lib/modules. Use a 23.0 systemd"
		eerror "profile, which is merged-usr, or merge /usr first."
		die "/lib is not a symlink to usr/lib"
	fi
	kernel-install_pkg_pretend
}

pkg_setup() {
	llvm-r2_pkg_setup
	rust_pkg_setup
	kernel-build_pkg_setup
}

src_prepare() {
	default

	# 7.3.0_p20261219 -> 7.3.0-p20261219, which kernel-build checks KV_FULL against.
	local extraversion=${PV#$(ver_cut 1-3)}
	sed -i -e "s:^\(EXTRAVERSION =\).*:\1 ${extraversion/_/-}:" Makefile || die

	# Aurora's fully resolved distribution config is the base. Its in-tree
	# asahi.config owns the shared Apple hardware settings, as in linux-aurora.
	# It keeps Aurora's DEBUG_INFO and BTF, hence pahole; module signing
	# follows USE=modules-sign through kernel-build_merge_configs.
	cp "${WORKDIR}/aurora.config" .config || die

	local myversion="-aurora-dist"
	cat > "${T}/version.config" <<-EOF || die
		CONFIG_LOCALVERSION="${myversion}"
		# CONFIG_LOCALVERSION_AUTO is not set
	EOF

	local merge_configs=(
		arch/arm64/configs/asahi.config
		"${T}/version.config"
		"${FILESDIR}/aurora-gentoo.config"
	)

	kernel-build_merge_configs "${merge_configs[@]}"

	# SECURITY_LOCKDOWN_LSM selects MODULE_SIG, so USE=-modules-sign cannot
	# turn signature checking off; it only stops modules being signed. Sign
	# them with the build's throwaway key, as Aurora does: on a verified boot
	# APPLE_AURORA_BOOT_SECURITY_LOCKDOWN raises lockdown to integrity, which
	# refuses unsigned modules.
	if ! use modules-sign; then
		./scripts/config --file .config --enable MODULE_SIG_ALL || die
	fi
}

src_configure() {
	# Aurora builds and qualifies this kernel with clang and lld (LLVM=1).
	# kernel-build passes CC, LD and the binutils explicitly, so set them here.
	export CC="${CHOST}-clang" CXX="${CHOST}-clang++" LD="ld.lld"
	export AR="llvm-ar" NM="llvm-nm" STRIP="llvm-strip" OBJCOPY="llvm-objcopy"
	export OBJDUMP="llvm-objdump" READELF="llvm-readelf"
	export LLVM=1

	kernel-build_src_configure

	local config="${WORKDIR}/modprep/.config"
	"${EPYTHON}" "${WORKDIR}/validate-config.py" arch/arm64/configs/asahi.config "${config}" ||
		die "Kconfig dropped options asahi.config requires"

	local option
	# aura moves the kernel into the CTXR window on M3 and later; a kernel
	# without CTXR_EXECMEM faults its secondary CPUs.
	# MODULE_SIG_ALL: see src_prepare.
	for option in RUST ARM64_CTXR_EXECMEM ARM64_16K_PAGES MODULE_SIG_ALL; do
		grep -qx "CONFIG_${option}=y" "${config}" ||
			die "CONFIG_${option}=y is required"
	done
	for option in DM_CRYPT BTRFS_FS EXT4_FS VFAT_FS HID_GENERIC; do
		grep -Eqx "CONFIG_${option}=[ym]" "${config}" ||
			die "CONFIG_${option} (y or m) is required"
	done
	# U-Boot places a plain Image inside the CTXR window.
	grep -qx "CONFIG_EFI_ZBOOT=y" "${config}" &&
		die "CONFIG_EFI_ZBOOT must stay off on Aurora's boot chain"
}

src_install() {
	kernel-build_src_install

	# update-aura (Aurora's bootchain_arch.py) reads the trees from
	# /usr/lib/modules/<release>/dtbs and the DT ABI generation from dtb-abi.
	dosym dtb "/lib/modules/${KV_FULL}/dtbs"
	echo "${AURORA_DTB_ABI}" > "${T}/dtb-abi" || die
	insinto "/lib/modules/${KV_FULL}"
	doins "${T}/dtb-abi"
}

pkg_postinst() {
	kernel-build_pkg_postinst

	elog "installkernel ran update-aura, which stages Stage 2 (aura, this kernel's"
	elog "device tree and U-Boot) as a trial. aurora-stage2-commit.service commits it"
	elog "on the next successful boot; otherwise the previous Stage 2 comes back."
}

pkg_postrm() {
	kernel-install_pkg_postrm

	# A removed kernel may have held Stage 2 to an older DT ABI generation.
	if [[ -z ${REPLACED_BY_VERSION} && -z ${ROOT} && -x /usr/bin/update-aura ]]; then
		/usr/bin/update-aura ||
			ewarn "update-aura kept the previous Stage 2; see its message above"
	fi
}
