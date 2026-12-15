# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Virtual to depend on any Distribution Kernel (Aurora Silicon)"
SLOT="0/${PVR}"
KEYWORDS="~arm64"

RDEPEND="
	~sys-kernel/aurora-kernel-${PV}
"
