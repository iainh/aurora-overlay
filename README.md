# aurora-overlay

A Gentoo ebuild repository for Apple Silicon Macs running Aurora Silicon's Linux stack ([github.com/aurora-silicon](https://github.com/aurora-silicon)). The first target is the M4 Pro (t6040) MacBook Pro.

It packages the boot chain with the same pins as Aurora's Arch Linux ARM Testing channel (alarm-aurora `sources.json`), so the kernel, its device trees, aura and U-Boot stay the set Aurora qualifies.

| Package | What it is |
| --- | --- |
| `sys-kernel/aurora-kernel` | aurora-silicon/linux `main`, built as a distribution kernel with Aurora's own config (clang/lld, Rust 1.99). Installs `/usr/lib/modules/<release>/{dtbs,dtb-abi}` for update-m1n1. |
| `virtual/dist-kernel` | Points module packages at `aurora-kernel`. |
| `dev-util/bindgen` (`-r100`) | bindgen 0.73.2 with the two layout repairs Aurora's kernel requires. |
| `sys-boot/aura` | Aurora's m1n1 fork: the ESP Stage 2 build and the monitor-free marker. |
| `sys-boot/u-boot-aurora` | Aurora's U-Boot (`aurora-wip`). |
| `sys-apps/aurora-scripts` | Aurora's trial-then-commit `update-m1n1`, its systemd commit and guard units, the dracut modules (vendor firmware, USB4, display, early KMS, peripherals), `aurora-harden-grub` and installkernel hooks. |
| `sys-apps/aurora-meta` | Pulls in all of the above, GRUB and linux-firmware. |

Requirements: a merged-usr systemd profile (`default/linux/arm64/23.0/.../systemd`), `ACCEPT_KEYWORDS="~arm64"`, `dev-lang/rust` with the `aarch64-unknown-none-softfloat` target, and installkernel with `dracut grub`. The [gentoo-aurora](../gentoo-aurora) repository has the Portage configuration and the install procedure.

Not packaged yet: Aurora's Mesa, PipeWire patches and speakerguardd (audio), upower, aurora-bless, Touch ID.

## Status

Nothing here has been built or booted on hardware. The ebuilds pass `pkgcheck scan`, and their Manifests are generated from the pinned distfiles.

## Bumping

Run `gentoo-aurora/scripts/sync-pins.py` to compare with alarm-aurora. Move the kernel, aura and U-Boot together, then regenerate Manifests with `pkgdev manifest` (or `gentoo-aurora/scripts/manifest-dist.py` without Portage).
