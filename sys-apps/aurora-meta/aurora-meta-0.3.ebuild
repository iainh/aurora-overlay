# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Meta package for Gentoo on Apple Silicon Macs with the Aurora Silicon stack"
HOMEPAGE="https://aurorasilicon.org/"
S="${WORKDIR}"

LICENSE="metapackage"
SLOT="0"
KEYWORDS="~arm64"
IUSE="+audio bless firstboot +mesa touchid +upower"

# The boot chain (kernel, aura, U-Boot, the Stage 2 updater), Aurora's
# hardware settings (aurora-system-fixes) and hardware video (the AVD
# firmware and the VA-API driver), all on every ALARM image, are always
# pulled in. The rest follows Aurora's ALARM images:
#   mesa:    Aurora's Mesa (Gallium asahi, Vulkan Honeykrisp), matched to the kernel
#   audio:   speakerguardd v2, Aurora's PipeWire and speaker configuration
#   upower:  Aurora's UPower (charge limit, macsmc-battery estimates)
#   bless:   aurora-bless (startup disk; NVRAM, Bluetooth and Wi-Fi sync by USE)
#   firstboot: first-boot setup and disk encryption, for a system the native
#            Aurora installer installed (the aurora/* profiles turn it on)
#   touchid: the Secure Enclave userspace, Touch ID and Aurora's libfprint/fprintd
RDEPEND="
	media-libs/libva-v4l2-request-avd
	sys-apps/aurora-scripts
	sys-apps/aurora-system-fixes
	sys-boot/aura
	sys-boot/grub[grub_platforms_efi-64]
	sys-boot/u-boot-aurora
	sys-firmware/avd-fw
	sys-kernel/linux-firmware
	virtual/dist-kernel:=
	audio? ( media-libs/aurora-audio )
	bless? ( sys-apps/aurora-bless )
	firstboot? ( sys-apps/aurora-platform )
	mesa? ( media-libs/mesa[video_cards_asahi] )
	touchid? ( sys-apps/aurora-sep )
	upower? ( sys-power/upower )
"
