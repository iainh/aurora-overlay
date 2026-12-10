# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's libva-v4l2_request fork with alarm-aurora's seven patches, as its
# libva-v4l2-request-avd 1.3.r11-6 builds it (7d6326c): VA-API decoding on
# the Apple Video Decoder (AVD, V4L2 Request) and H.264/HEVC encoding on the
# Apple Video Encoder (AVE, V4L2 M2M). It needs the AVD firmware
# (sys-firmware/avd-fw).
#
# The driver is also installed as aurora_drv_video.so, after the name of the
# Aurora kernel's GPU render node driver, so libva finds it without
# LIBVA_DRIVER_NAME; asahi_drv_video.so covers the Asahi kernel's name.
#
# PV: upstream 1.3.r11, the second _p alarm-aurora's pkgrel.

VA_COMMIT="4781759f430c2ee523b9395ce697743793bd78f9"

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

PATCHES=(
	"${FILESDIR}"/0001-offline-test-portability.patch
	# Chrome AV1 on AVD (omacom/libva-v4l2_request#114).
	"${FILESDIR}"/0002-av1-chrome.patch
	"${FILESDIR}"/0003-av1-multitile.patch
	# H.264 High 10 for libavcodec clients without LIBVA_V4L2_H264_HIGH10.
	"${FILESDIR}"/0004-driver-offer-H.264-High-10-to-libavcodec-clients-by-default.patch
	# 10-bit HEVC, AV1 and VP9 into P010 surfaces when the AVD writes P010.
	"${FILESDIR}"/0005-surface-decode-10-bit-into-P010-surfaces-when-the-de.patch
	# H.264/HEVC encoding on the AVE, and its offline tests.
	"${FILESDIR}"/0006-encode-add-VAEntrypointEncSlice-H.264-HEVC-V4L2-M2M-backend.patch
	"${FILESDIR}"/0007-tests-add-offline-Apple-AVE-V4L2-M2M-encode-unit-suite.patch
)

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
	dosym v4l2_request_drv_video.so "${driverdir}"/asahi_drv_video.so

	dodoc docs/SUPPORT.md
}

pkg_postinst() {
	elog "Check the driver with: vainfo --display drm"
	elog "For hardware decoding in ffmpeg and mpv, build media-video/ffmpeg with USE=vaapi."
}
