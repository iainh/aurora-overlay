# Copyright 2022-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# From chadmed's asahi overlay. Aurora's speaker upgrade
# (sys-apps/aurora-speaker-upgrade) reads Apple's LZFSE-compressed
# restore-image files with liblzfse.

inherit cmake

DESCRIPTION="LZFSE compression library and command line tool"
HOMEPAGE="https://github.com/lzfse/lzfse"
SRC_URI="https://github.com/lzfse/lzfse/archive/refs/tags/lzfse-${PV}.tar.gz"
S="${WORKDIR}/${PN}-lzfse-${PV}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~arm64"
