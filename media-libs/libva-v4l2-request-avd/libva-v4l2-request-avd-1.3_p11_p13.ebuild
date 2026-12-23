# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's libva-v4l2_request fork, as alarm-aurora's libva-v4l2-request-avd
# 1.3.r11-13 builds it: VA-API decoding on the Apple Video Decoder (AVD, V4L2
# Request) and H.264/HEVC encoding on the Apple Video Encoder (AVE, V4L2 M2M).
# The patches alarm-aurora carried are in the fork since bdb86cb5. It needs
# the AVD firmware (sys-firmware/avd-fw).
#
# The driver is also installed as aurora_drv_video.so and
# aurora-agx_drv_video.so, after the names of the Aurora kernel's GPU render
# node drivers (drm/asahi and drm/aurora), so libva finds it without
# LIBVA_DRIVER_NAME. GST_VA_ALL_DRIVERS=1 lets GStreamer's va plugin use it.
#
# PV: upstream 1.3.r11, the second _p alarm-aurora's pkgrel.

VA_COMMIT="50a08c741eb22a7cc155b65d0c06b017fa70e506"

inherit meson

DESCRIPTION="VA-API driver for the Apple AVD V4L2 Request decoder and AVE V4L2 M2M encoder"
HOMEPAGE="https://github.com/aurora-silicon/libva-v4l2_request"
SRC_URI="
	https://github.com/aurora-silicon/libva-v4l2_request/archive/${VA_COMMIT}.tar.gz
		-> libva-v4l2_request-${VA_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/libva-v4l2_request-${VA_COMMIT}"

LICENSE="GPL-3+"
SLOT="0"
KEYWORDS="~arm64"
# The offline suite assumes no real V4L2 devices: on a Mac with the AVD and
# AVE bound, the tests that mock open() and ioctl() reach /dev/video* and
# abort. Two more need ffmpeg[x265].
RESTRICT="test"

RDEPEND="
	media-libs/libva:=
	sys-firmware/avd-fw
	x11-libs/libdrm
"
# AV1 stateless decoding and the HEVC fields the driver uses are Linux 6.5 UAPI.
DEPEND="
	media-libs/libva
	x11-libs/libdrm
	>=sys-kernel/linux-headers-6.5
"
BDEPEND="virtual/pkgconfig"

src_configure() {
	local emesonargs=(
		-Ddriverdir="$($(tc-getPKG_CONFIG) --variable=driverdir libva)"
		# Portage strips.
		-Dstrip=false
		-Dcodec_h264=enabled
		-Dcodec_hevc=enabled
		-Dcodec_vp9=enabled
		-Dcodec_av1=enabled
	)
	meson_src_configure
}

src_install() {
	meson_src_install

	local driverdir
	driverdir=$($(tc-getPKG_CONFIG) --variable=driverdir libva) || die
	dosym v4l2_request_drv_video.so "${driverdir}"/aurora_drv_video.so
	dosym v4l2_request_drv_video.so "${driverdir}"/aurora-agx_drv_video.so

	# gst-plugin-va uses only the Intel, AMD and NVIDIA drivers unless
	# GST_VA_ALL_DRIVERS is set; a value the user sets wins. One file for
	# the systemd user session, one for login shells.
	insinto /usr/lib/environment.d
	doins "${FILESDIR}"/60-aurora-vaapi.conf
	insinto /etc/profile.d
	doins "${FILESDIR}"/aurora-vaapi.sh

	dodoc docs/SUPPORT.md
}

pkg_postinst() {
	elog "Check the driver with: vainfo --display drm"
	elog "For hardware decoding in ffmpeg and mpv, build media-video/ffmpeg with USE=vaapi."
}
