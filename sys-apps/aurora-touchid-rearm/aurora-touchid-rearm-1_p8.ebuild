# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Re-arms Touch ID with the password after a lockout, and applies
# require_password_after_boot (/etc/aurora/touchid.conf) at boot:
# aurora-sep-userspace's touchid-rearm (pam_aurora_touchid.so, a socket-
# activated helper and aurora-touchid-boot.service), built as alarm-aurora's
# aurora-touchid-rearm 1-8 builds it. PV: pkgver, _p the pkgrel.
#
# Pin: alarm-aurora sources.json "aurora-touchid-rearm".
#
# Differences from Arch: the helper's PAM service goes in /etc/pam.d, because
# Gentoo's PAM looks for vendor stacks in /usr/share/pam and not in
# /usr/lib/pam.d. The module only acts once listed in system-auth, which
# sys-apps/aurora-sep's touchid-pam does (see that package).

SEP_COMMIT="068b56677595bd5db90769c633f3cb21d91da27d"

PYTHON_COMPAT=( python3_{12..14} )

inherit pam python-any-r1 systemd toolchain-funcs

DESCRIPTION="Re-arm Touch ID with the password after a lockout"
HOMEPAGE="https://github.com/aurora-silicon/aurora-sep-userspace"
SRC_URI="
	https://github.com/aurora-silicon/aurora-sep-userspace/archive/${SEP_COMMIT}.tar.gz
		-> aurora-sep-userspace-${SEP_COMMIT:0:12}.tar.gz
"
S="${WORKDIR}/aurora-sep-userspace-${SEP_COMMIT}/touchid-rearm"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~arm64"
IUSE="test"
RESTRICT="!test? ( test )"

DEPEND="sys-libs/pam"
RDEPEND="
	${DEPEND}
	sys-apps/systemd
"
BDEPEND="test? ( ${PYTHON_DEPS} )"

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_compile() {
	# The Makefile appends -std=gnu11 and WARN to CFLAGS from the environment.
	emake CC="$(tc-getCC)" WARN="-Wall -Wextra"
}

src_test() {
	emake CC="$(tc-getCC)" WARN="-Wall -Wextra" check
}

src_install() {
	exeinto /usr/libexec
	doexe aurora-touchid-rearm
	dopammod pam_aurora_touchid.so
	newpamd aurora-touchid-rearm.pam aurora-touchid-rearm
	systemd_dounit aurora-touchid-rearm.socket aurora-touchid-rearm@.service \
		aurora-touchid-boot.service
	insinto /etc/aurora
	doins touchid.conf
	dodoc README.md

	insinto /usr/lib/systemd/system-preset
	newins - 80-aurora-touchid-rearm.preset <<-EOF
		enable aurora-touchid-rearm.socket
		enable aurora-touchid-boot.service
	EOF
}

pkg_postinst() {
	# Arch's post_install: preset once, on the first install.
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		systemctl --root="${ROOT:-/}" --preset-mode=enable-only preset \
			aurora-touchid-rearm.socket aurora-touchid-boot.service >/dev/null 2>&1 ||
			ewarn "Enable aurora-touchid-rearm.socket and aurora-touchid-boot.service"
		elog "aurora-touchid-rearm.socket listens from the next boot, or now after"
		elog "  systemctl start aurora-touchid-rearm.socket"
	fi
}
