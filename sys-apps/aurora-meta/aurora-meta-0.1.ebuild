# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Meta package for Gentoo on Apple Silicon Macs with the Aurora Silicon stack"
HOMEPAGE="https://aurorasilicon.org/"
S="${WORKDIR}"

LICENSE="metapackage"
SLOT="0"
KEYWORDS="~arm64"

# The boot chain: kernel, aura, U-Boot and the Stage 2 updater. Graphics
# (Aurora's Mesa) and audio (speakerguardd, Aurora's PipeWire) come later.
RDEPEND="
	sys-apps/aurora-scripts
	sys-boot/aura
	sys-boot/grub[grub_platforms_efi-64]
	sys-boot/u-boot-aurora
	sys-kernel/linux-firmware
	virtual/dist-kernel:=
"
