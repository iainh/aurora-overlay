# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's libfprint (alarm-aurora packages/libfprint-aurora): ::gentoo's
# libfprint-1.94.10 ebuild on the upstream snapshot Aurora pins
# (sources.json "libfprint-aurora", version 1.94.100), with the Apple Secure
# Enclave driver ("aurora", /dev/sep-bio), Aurora's 0002-0012 patches, the
# apple-sep UAPI header they build against, and the fprintd drop-in that lets
# fprintd open /dev/sep-bio and read the lid switch.
#
# Differences from ::gentoo: no USE=tod (the TOD patches do not apply to this
# snapshot), and the test-timeout patch is dropped (its context no longer
# matches tests/meson.build).
#
# 0012 reports a full enclave as FP_DEVICE_ERROR_DATA_FULL. An fprintd without
# Aurora's 0006 answers that by deleting a print it does not know, which on
# the SEP may belong to macOS; hence the blocker on fprintd below.

LIBFPRINT_COMMIT="80a4b5ec612892c5c056c48dddaa561452cf37ec"
ALARM_COMMIT="aac9dd2e954d46cbf588f04d8b61682c0a978881"

inherit flag-o-matic meson udev

DESCRIPTION="Library to add support for consumer fingerprint readers (Aurora SEP driver)"
HOMEPAGE="
	https://fprint.freedesktop.org/
	https://gitlab.freedesktop.org/libfprint/libfprint
	https://github.com/aurora-silicon/aurora-sep-userspace
"
SRC_URI="
	https://gitlab.freedesktop.org/${PN}/${PN}/-/archive/${LIBFPRINT_COMMIT}/${PN}-${LIBFPRINT_COMMIT}.tar.bz2
		-> ${P}.tar.bz2
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/${PN}-${LIBFPRINT_COMMIT}"

LICENSE="LGPL-2.1+"
SLOT="2"
KEYWORDS="~arm64"
IUSE="examples gtk-doc +introspection"

RDEPEND="
	dev-libs/glib:2
	dev-libs/libgudev
	>=dev-libs/openssl-3:=
	dev-python/pygobject
	dev-libs/libgusb
	x11-libs/pixman
	examples? (
		x11-libs/gdk-pixbuf:2
		x11-libs/gtk+:3
	)
"

DEPEND="${RDEPEND}"

BDEPEND="
	dev-util/glib-utils
	sys-devel/gettext
	virtual/pkgconfig
	gtk-doc? ( dev-util/gtk-doc )
	introspection? (
		>=dev-libs/gobject-introspection-1.82.0-r2
		dev-libs/libgusb[introspection]
	)
"

PDEPEND=">=sys-auth/fprintd-1.94.5-r100"
RDEPEND+=" !<sys-auth/fprintd-1.94.5-r100"

AURORA="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages/libfprint-aurora"

PATCHES=(
	"${AURORA}/libfprint-1.94.100-apple-sep.patch"
	"${AURORA}/0002-aurora-report-unusable-captures-as-retries.patch"
	"${AURORA}/0003-hide-lid-covered-readers-while-the-lid-is-closed.patch"
	"${AURORA}/0004-aurora-refuse-unbound-enrollment.patch"
	"${AURORA}/0005-aurora-support-v4-and-v5.patch"
	"${AURORA}/0006-aurora-report-finger-lift-and-lockout.patch"
	"${AURORA}/0007-aurora-name-retry-causes-and-keep-waiting.patch"
	"${AURORA}/0008-aurora-report-the-touch-id-lockout-as-locked-out.patch"
	"${AURORA}/0009-aurora-say-why-touch-id-needs-the-password.patch"
	"${AURORA}/0010-let-a-front-end-ask-whether-the-reader-needs-the-password.patch"
	"${AURORA}/0011-run-a-close-requested-during-suspend-after-resume.patch"
	"${AURORA}/0012-aurora-report-fingerprint-storage-full.patch"
)

# As this version introduces metainfo for appstreamcli checking,
# we neeed to disable network access during the tests.
export AS_VALIDATE_NONET="true"

src_prepare() {
	default
	# The driver includes <linux/apple-sep.h>, which kernel headers lack.
	mkdir -p aurora-uapi/linux || die
	cp "${AURORA}/apple-sep.h" aurora-uapi/linux/ || die
}

src_configure() {
	append-cppflags "-I${S}/aurora-uapi"

	# TODO: wire up test deps (cairo, pygobject, etc) for extra tests
	# currently skipped.
	local emesonargs=(
		$(meson_use examples gtk-examples)
		$(meson_use gtk-doc doc)
		$(meson_use introspection introspection)
		-Ddrivers=all
		-Dinstalled-tests=false
		-Dudev_rules=enabled
		-Dudev_rules_dir=$(get_udevdir)/rules.d
	)

	meson_src_configure
}

src_install() {
	meson_src_install

	# Lets fprintd open /dev/sep-bio and read the lid switch.
	insinto /usr/lib/systemd/system/fprintd.service.d
	newins "${AURORA}/fprintd-lid-switch.conf" 50-libfprint-lid-switch.conf
}

pkg_postinst() {
	udev_reload
}

pkg_postrm() {
	udev_reload
}
