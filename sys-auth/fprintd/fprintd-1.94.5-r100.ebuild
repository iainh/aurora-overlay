# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's fprintd (alarm-aurora packages/fprintd-aurora, pkgrel 6): ::gentoo's
# fprintd-1.94.5 with Aurora's 0001-0006 patches. They keep a print when
# deleting it from the device fails, report a Touch ID lockout and fall back to
# the password, say why the reader needs the password, do not ask for a finger
# the reader will not take, add opt-in polkit fingerprint cancellation, and
# report full enclave storage instead of deleting a print to make room (0006,
# required by Aurora's libfprint 0012). They use enum values and functions
# only Aurora's libfprint 1.94.100 has.

PYTHON_COMPAT=( python3_{11..14} )

ALARM_COMMIT="aac9dd2e954d46cbf588f04d8b61682c0a978881"

inherit meson pam python-any-r1 systemd

MY_P="${PN}-v${PV}"

DESCRIPTION="D-Bus service to access fingerprint readers"
HOMEPAGE="
	https://gitlab.freedesktop.org/libfprint/fprintd
	https://github.com/aurora-silicon/aurora-sep-userspace
"
SRC_URI="
	https://gitlab.freedesktop.org/libfprint/${PN}/-/archive/v${PV}/${MY_P}.tar.bz2
	https://github.com/aurora-silicon/alarm-aurora/archive/${ALARM_COMMIT}.tar.gz
		-> alarm-aurora-${ALARM_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/${MY_P}"

LICENSE="GPL-2+"
SLOT="0"
KEYWORDS="~arm64"
IUSE="doc pam selinux systemd test"
RESTRICT="!test? ( test )"

RDEPEND="
	dev-libs/glib:2
	>=sys-auth/libfprint-1.94.100:2
	sys-auth/polkit
	pam? (
		sys-libs/pam
		systemd? ( sys-apps/systemd:= )
		!systemd? ( sys-auth/elogind:= )
	)
"

DEPEND="
	${RDEPEND}
	test? (
		$(python_gen_any_dep '
			dev-python/python-dbusmock[${PYTHON_USEDEP}]
			dev-python/dbus-python[${PYTHON_USEDEP}]
			dev-python/pycairo[${PYTHON_USEDEP}]
			pam? ( sys-libs/pam_wrapper[${PYTHON_USEDEP}] )
		')
	)
"

BDEPEND="
	dev-lang/perl
	>=dev-util/gdbus-codegen-2.80.5-r1
	dev-util/glib-utils
	virtual/pkgconfig
	doc? (
		dev-libs/libxml2
		dev-libs/libxslt
		dev-util/gtk-doc
	)
	test? ( ${PYTHON_DEPS} )
"

RDEPEND+=" selinux? ( sec-policy/selinux-fprintd )"

AURORA="${WORKDIR}/alarm-aurora-${ALARM_COMMIT}/packages/fprintd-aurora"

PATCHES=(
	"${FILESDIR}/fprintd-1.94.3-test-optional.patch"
	"${AURORA}/0001-preserve-print-on-device-delete-failure.patch"
	"${AURORA}/0002-report-lockout-and-fall-back-to-the-password.patch"
	"${AURORA}/0003-say-why-the-reader-needs-the-password.patch"
	"${AURORA}/0004-dont-ask-for-a-finger-the-reader-will-not-take.patch"
	"${AURORA}/0005-opt-in-polkit-fingerprint-cancellation.patch"
	"${AURORA}/0006-aurora-report-data-full-without-garbage-collection.patch"
)

python_check_deps() {
	if use pam; then
		python_has_version -d "sys-libs/pam_wrapper[${PYTHON_USEDEP}]"
	fi

	python_has_version -d "dev-python/python-dbusmock[${PYTHON_USEDEP}]" &&
	python_has_version -d "dev-python/dbus-python[${PYTHON_USEDEP}]" &&
	python_has_version -d "dev-python/pycairo[${PYTHON_USEDEP}]"
}

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_configure() {
	local emesonargs=(
		$(meson_use test tests)
		$(meson_use pam)
		-Dgtk_doc=$(usex doc true false)
		-Dman=true
		-Dsystemd_system_unit_dir=$(systemd_get_systemunitdir)
		-Dpam_modules_dir=$(getpam_mod_dir)
		-Dlibsystemd=$(usex systemd libsystemd libelogind)
	)
	meson_src_configure
}

src_install() {
	meson_src_install

	dodoc AUTHORS NEWS README TODO
	newdoc pam/README README.pam_fprintd
	dodoc "${AURORA}/password-switch.md"
}

pkg_postinst() {
	elog "Please take a look at README.pam_fprintd for integration docs."
}
