# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Aurora's fork of asahi-nvram (asahi-bless, asahi-nvram, asahi-btsync,
# asahi-wifisync) with Neo NVRAM (v3) support, shared NOR write locking, BlueZ
# SDP resolution and reconnect units for btsync, NetworkManager units for
# wifisync, and aurora-panel-nits, which shares the panel brightness with the
# boot loader. alarm-aurora builds it as the split package aurora-bless; this
# ebuild builds the parts selected by USE. Pin from alarm-aurora sources.json.
# Like alarm-aurora, the asahi-* names are kept as symlinks.

CRATES="
	adler32@1.2.0
	anstream@0.6.18
	anstyle@1.0.10
	anstyle-parse@0.2.6
	anstyle-query@1.1.2
	anstyle-wincon@3.0.6
	bitflags@2.6.0
	cfg-if@1.0.0
	cfg_aliases@0.2.1
	clap@4.5.21
	clap_builder@4.5.21
	clap_derive@4.5.18
	clap_lex@0.7.3
	colorchoice@1.0.3
	crc@3.2.1
	crc-catalog@2.4.0
	crc32fast@1.4.2
	dbus@0.9.7
	getrandom@0.2.15
	gpt@3.1.0
	heck@0.5.0
	is_terminal_polyfill@1.70.1
	libc@0.2.164
	libdbus-sys@0.2.5
	log@0.4.22
	nix@0.29.0
	pkg-config@0.3.31
	proc-macro2@1.0.92
	quote@1.0.37
	strsim@0.11.1
	syn@2.0.89
	unicode-ident@1.0.14
	utf8parse@0.2.2
	uuid@1.11.0
	wasi@0.11.0+wasi-snapshot-preview1
	winapi@0.3.9
	winapi-i686-pc-windows-gnu@0.4.0
	winapi-x86_64-pc-windows-gnu@0.4.0
	windows-sys@0.59.0
	windows-targets@0.52.6
	windows_aarch64_gnullvm@0.52.6
	windows_aarch64_msvc@0.52.6
	windows_i686_gnu@0.52.6
	windows_i686_gnullvm@0.52.6
	windows_i686_msvc@0.52.6
	windows_x86_64_gnu@0.52.6
	windows_x86_64_gnullvm@0.52.6
	windows_x86_64_msvc@0.52.6
"

RUST_MIN_VER="1.74.0"

inherit cargo linux-info systemd udev

COMMIT="8cbf35282c2170d7cdf7a805d803189d2b8e5954"

DESCRIPTION="Apple Silicon startup disk selector and NVRAM tools with Neo NVRAM support"
HOMEPAGE="https://github.com/aurora-silicon/aurora-bless"
SRC_URI="
	https://github.com/aurora-silicon/aurora-bless/archive/${COMMIT}.tar.gz -> ${P}.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/${PN}-${COMMIT}"

LICENSE="MIT"
# Dependent crate licenses
LICENSE+=" Apache-2.0 MIT Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~arm64"
IUSE="+bless bluetooth nvram panel-nits test wifi"
REQUIRED_USE="|| ( bless bluetooth nvram panel-nits wifi )"
RESTRICT="!test? ( test )"

# btsync and wifisync talk to bluetoothd and NetworkManager over D-Bus
# (libdbus through the dbus crate).
DEPEND="
	bluetooth? ( sys-apps/dbus )
	wifi? ( sys-apps/dbus )
"
RDEPEND="
	${DEPEND}
	bless? ( !sys-apps/asahi-bless )
	bluetooth? (
		!net-misc/asahi-btsync
		net-wireless/bluez
		sys-apps/systemd
	)
	nvram? ( !sys-apps/asahi-nvram )
	panel-nits? ( sys-apps/systemd )
	wifi? ( sys-apps/systemd )
"
BDEPEND="
	bluetooth? ( virtual/pkgconfig )
	wifi? ( virtual/pkgconfig )
"

pkg_pretend() {
	if use kernel_linux; then
		linux_config_exists || die "No suitable kernel configuration could be found"
		CONFIG_EXTRA="~MTD_SPI_NOR"
		check_extra_config
	fi
}

pkg_setup() {
	linux-info_pkg_setup
	rust_pkg_setup
}

_aurora_bless_pkgs() {
	local -A crates=(
		[bless]=aurora-bless
		[bluetooth]=aurora-btsync
		[nvram]=aurora-nvram
		[panel-nits]=aurora-panel-nits
		[wifi]=aurora-wifisync
	)
	local flag
	for flag in bless bluetooth nvram panel-nits wifi; do
		use "${flag}" && echo "-p ${crates[${flag}]}"
	done
}

src_compile() {
	cargo_src_compile --locked $(_aurora_bless_pkgs)
}

src_test() {
	cargo_src_test --locked -p apple-nvram $(_aurora_bless_pkgs)
}

src_install() {
	local bin="$(cargo_target_dir)" unitdir="$(systemd_get_systemunitdir)"

	if use bless; then
		dobin "${bin}/aurora-bless"
		dosym aurora-bless /usr/bin/asahi-bless
	fi

	if use nvram; then
		dobin "${bin}/aurora-nvram"
		dosym aurora-nvram /usr/bin/asahi-nvram
		newdoc aurora-nvram/README.md README.nvram.md
		dodoc NEO.md
	fi

	if use bluetooth; then
		dobin "${bin}/aurora-btsync"
		dosym aurora-btsync /usr/bin/asahi-btsync
		local etc=aurora-btsync/etc
		systemd_dounit "${etc}"/systemd/system/aurora-btsync{,-resolve,-connect}.service
		# Started again on wake-up, as alarm-aurora links it.
		dosym ../aurora-btsync-connect.service \
			"${unitdir}/suspend.target.wants/aurora-btsync-connect.service"
		dosym aurora-btsync.service "${unitdir}/asahi-btsync.service"
		udev_dorules "${etc}/udev/rules.d/96-aurora-btsync.rules"
		newdoc aurora-btsync/README.md README.btsync.md
	fi

	if use wifi; then
		dobin "${bin}/aurora-wifisync"
		systemd_dounit aurora-wifisync/etc/systemd/system/aurora-wifisync.service
		udev_dorules aurora-wifisync/etc/udev/rules.d/96-aurora-wifisync.rules
		newdoc aurora-wifisync/README.md README.wifisync.md
	fi

	if use panel-nits; then
		# What aurora-panel-nits/Makefile installs; the drop-in keeps its name
		# so the README's way of switching it off still applies.
		dobin "${bin}/aurora-panel-nits"
		local sd=aurora-panel-nits/systemd
		systemd_dounit "${sd}/aurora-panel-nits.service"
		insinto "${unitdir}/systemd-backlight@backlight:apple-panel-bl.service.d"
		doins "${sd}/50-aurora-panel-nits.conf"
		udev_dorules "${sd}/90-aurora-panel-nits.rules"
		newdoc aurora-panel-nits/README.md README.panel-nits.md
	fi

	dodoc README.md
}

pkg_postinst() {
	udev_reload

	if use wifi && ! has_version net-misc/networkmanager; then
		elog "aurora-wifisync writes NetworkManager keyfiles; its unit only runs"
		elog "when /etc/NetworkManager exists (net-misc/networkmanager)."
	fi
}

pkg_postrm() {
	udev_reload
}
