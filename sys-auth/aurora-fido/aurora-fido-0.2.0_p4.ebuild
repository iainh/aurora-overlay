# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Touch ID as a FIDO2/U2F security key (aurora-sep-userspace's fido/), built
# as alarm-aurora's aurora-fido 0.2.0-4 builds it: aurora-fidod makes a uhid
# security key whose keys live in the Secure Enclave (/dev/sep-key), plus the
# optional per-user passkey agent. Installed off; `aurora-fido enable` turns
# it on. PV: pkgver, _p the pkgrel.
#
# Pin: alarm-aurora sources.json "aurora-fido".

SEP_COMMIT="068b56677595bd5db90769c633f3cb21d91da27d"

PYTHON_COMPAT=( python3_{12..14} )

inherit linux-info optfeature python-single-r1 toolchain-funcs udev

DESCRIPTION="Touch ID as a FIDO2/U2F security key for WebAuthn, SSH and pam_u2f"
HOMEPAGE="https://github.com/aurora-silicon/aurora-sep-userspace"
SRC_URI="
	https://github.com/aurora-silicon/aurora-sep-userspace/archive/${SEP_COMMIT}.tar.gz
		-> aurora-sep-userspace-${SEP_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-sep-userspace-${SEP_COMMIT}/fido"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

DEPEND="dev-libs/json-c:="
RDEPEND="
	${DEPEND}
	${PYTHON_DEPS}
	$(python_gen_cond_dep 'dev-python/cryptography[${PYTHON_USEDEP}]')
	sys-apps/aurora-sep
	sys-apps/systemd
"
BDEPEND="
	virtual/pkgconfig
	test? (
		${PYTHON_DEPS}
		$(python_gen_cond_dep 'dev-python/cryptography[${PYTHON_USEDEP}]')
	)
"

LIBEXECDIR=/usr/lib/aurora-fido

pkg_setup() {
	CONFIG_CHECK="~UHID ~KEYS ~CRYPTO_USER_API_AEAD"
	linux-info_pkg_setup
	python-single-r1_pkg_setup
}

src_compile() {
	# The Makefile appends its own flags to CFLAGS from the environment.
	emake CC="$(tc-getCC)" PKG_CONFIG="$(tc-getPKG_CONFIG)" \
		LIBEXECDIR="${LIBEXECDIR}" DOCDIR="/usr/share/doc/${PF}"
}

src_test() {
	# Software stand-ins: no root, no hardware.
	emake PYTHON="${EPYTHON}" check
}

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr LIBEXECDIR="${LIBEXECDIR}" \
		DOCDIR="/usr/share/doc/${PF}" UDEVRULESDIR="$(get_udevdir)/rules.d" install
	docompress -x "/usr/share/doc/${PF}/fido.md"
	python_fix_shebang "${ED}"/usr/bin "${ED}${LIBEXECDIR}"
	python_optimize "${ED}${LIBEXECDIR}"
}

pkg_postinst() {
	udev_reload
	elog "The Touch ID security key is installed off. Turn it on with"
	elog "  aurora-fido enable"
	optfeature "the \"Touch ID to sign in\" notification" x11-libs/libnotify
	optfeature "fido2-token and friends" dev-libs/libfido2
	optfeature "sudo and login with the security key" sys-auth/pam_u2f
	optfeature "the per-user passkey agent (vault = user)" dev-python/jeepney
}

pkg_postrm() {
	udev_reload
}
