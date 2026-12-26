# aurora-overlay

A Gentoo ebuild repository for Apple Silicon Macs running Aurora Silicon's Linux stack ([github.com/aurora-silicon](https://github.com/aurora-silicon)). The first target is the M4 Pro (t6040) MacBook Pro.

It packages the boot chain with the same pins as Aurora's Arch Linux ARM Testing channel (alarm-aurora `sources.json`), so the kernel, its device trees, aura and U-Boot stay the set Aurora qualifies.

| Package | What it is |
| --- | --- |
| `sys-kernel/aurora-kernel` | aurora-silicon/linux `main`, built as a distribution kernel with Aurora's own config (clang/lld, Rust on LLVM 23). Installs `/usr/lib/modules/<release>/{dtbs,dtb-abi}` for update-aura. |
| `virtual/dist-kernel` | Points module packages at `aurora-kernel`. |
| `dev-util/bindgen` (`-r100`) | bindgen 0.73.2 with the two layout repairs Aurora's kernel requires. |
| `sys-boot/aura` | Aurora's m1n1 fork: the ESP Stage 2 build, the monitor-free marker, and the published Stage 1 binaries for installer images. |
| `sys-boot/u-boot-aurora` | Aurora's U-Boot (`aurora-wip`). |
| `sys-apps/aurora-scripts` | Aurora's trial-then-commit `update-aura` (`update-m1n1` links to it), its systemd commit and guard units, the dracut modules (vendor firmware, USB4, display, early KMS, peripherals), `aurora-harden-grub`, installkernel hooks and a login reminder when the boot stub, Stage 1 or Stage 2 needs an upgrade. |
| `sys-apps/aurora-platform` | Root encryption, first-boot owner setup and the CPU power budget, for systems the native Aurora installer installed. |
| `sys-boot/aurora-stub-tools` | `aurora-stub`, `apfuse` and `aurora-upgrade`: upgrade the Mac's Aurora boot stub and Stage 1 from Linux (beta channel keys). Needs `sys-apps/aurora-bless[bless,nvram]`. |
| `media-libs/mesa`, `dev-util/mesa_clc` (`27.0.0_pre20261223`) | Aurora's Mesa fork (Gallium and Vulkan Honeykrisp drivers, named aurora), pinned to match the kernel's DRM UAPI. |
| `media-video/pipewire` (`-r100`) | PipeWire 1.6.12 with Aurora's 19 patches (`pipewire-speaker-graph` level 3). |
| `media-sound/speakerguardd` | speakerguardd v2: speaker protection as LV2 plugins in PipeWire's filter graph. |
| `media-libs/aurora-audio`, `alsa-ucm-conf-aurora`, `bankstown-lv2`, `triforce-lv2`, `lsp-plugins` (`-r100`) | Aurora's audio configuration (microphones; no speaker graphs), UCM profiles and DSP plugins. |
| `media-sound/alsa-utils` (`-r100`), `sys-apps/aurora-speaker-upgrade`, `app-arch/lzfse` | alsactl that skips locked controls, and the speaker stack upgrade tool. |
| `sys-power/upower` (`1.91.5_p1`) | Aurora's UPower: charge limit, macsmc-battery estimates, and keyboard backlight changes made by aurora-kbd-light. |
| `net-misc/networkmanager` (`-r101`) | NetworkManager 1.58.1 with upstream's two DHCP security fixes and Aurora's iwd patches: an activation requested before iwd's first scan waits for it instead of failing, and one failed connect to a known network is retried. |
| `sys-firmware/avd-fw`, `media-libs/libva-v4l2-request-avd` | Hardware video: Aurora's open AVD firmware (built with the system's LLVM 23, not Aurora's LLVM 22) and its VA-API driver for AVD decoding and AVE encoding. |
| `sys-apps/aurora-system-fixes` | The hardware settings of Aurora's aurora-system-fixes: PCIe ASPM substates, no realtime CPU utilization floor, Wi-Fi power save, host-played trackpad clicks, a reboot watchdog within the Apple watchdog's range, Neural Engine permissions, 2 MiB transparent huge pages, wake from USB input devices, external displays' DDC for the session, no 1 s early-boot mount stalls, bounded shutdown timeouts and zram swap; enables Bluetooth. |
| `sys-apps/aurora-bless` | Startup disk selection; NVRAM, Bluetooth, Wi-Fi sync and panel brightness by USE flag. |
| `sys-auth/libfprint` (`1.94.100`), `sys-auth/fprintd` (`-r100`) | Fingerprint stack with Aurora's Secure Enclave Touch ID driver. |
| `sys-apps/aurora-sep`, `aurora-touchid-rearm`, `aurora-xart`, `sys-auth/aurora-fido` | Secure Enclave userspace, Touch ID re-arm, xART tools and FIDO; LUKS and SSH security keys by USE flag. |
| `sys-apps/aurora-userpages` | `userpages`, from the kernel tree: runs a program and everything it starts with 4K userspace pages, which Valve's ARM64 Steam client, FEX and most games assume. |
| `games-util/aurora-steam-native` | `steam` and `aurora-play`: Valve's native ARM64 client, installed per user on the first start and run in a 4K page process tree, with Vulkan shader pre-caching on Borealis and Remote Play H.264 through FFmpeg and VA-API. Needs Mesa with `VIDEO_CARDS=zink` for its browser. |
| `games-util/aurora-gamemode` (`0.1.13_p21`) | Aurora's `/etc/gamemode.ini`: games run on the P cores with `schedutil` kept. `aurora-steam-native[gamemode]` pulls it in. |
| `app-emulation/aurora-proton` (`11.9_p19`) | Aurora Proton: GE-Proton11-9 (aarch64) with Aurora's rebuilt ntdll pair, win32u and winepulse, its FEX Wine libraries for x86 Windows games, and ARM64X DXVK and vkd3d-proton with Aurora's patches. `steam` prepares it per user on its next start. |
| `sys-apps/aurora-meta` | The boot chain, GRUB, linux-firmware, aurora-system-fixes and hardware video; USE `+mesa +audio +upower bless firstboot touchid` for the rest. |

Requirements: a merged-usr systemd profile (`default/linux/arm64/23.0/.../systemd`), `ACCEPT_KEYWORDS="~arm64"`, Rust (`dev-lang/rust-bin` is enough) with USE `rust-src rustfmt` for the kernel and `RUST_SYSROOTS="aarch64_unknown_none"` in `make.conf`, which provides the `aarch64-unknown-none-softfloat` std aura is built for, and installkernel with `dracut grub`. The [gentoo-aurora](https://github.com/iainh/gentoo-aurora) repository has the Portage configuration and the install procedure.

To add the overlay to an existing Gentoo system, put this in `/etc/portage/repos.conf/aurora.conf` and run `emaint sync -r aurora`:

```ini
[aurora]
location = /var/db/repos/aurora
sync-type = git
sync-uri = https://github.com/iainh/aurora-overlay.git
auto-sync = yes
priority = 100
```

The forks of ::gentoo packages (mesa, mesa_clc, pipewire, lsp-plugins, alsa-utils, upower, networkmanager, libfprint, fprintd) need the ::gentoo copies masked; gentoo-aurora's `portage/package.mask/aurora` does that.

The `aurora/minimal` profile (`profiles/aurora`) carries those masks, keywords and USE flags itself. gentoo-aurora's installer image uses it. Portage takes no wildcards in a profile, so a new package also needs a line in `profiles/aurora/base/package.accept_keywords`.

Not packaged: Aurora's desktop forks (kwin, mutter, iwd, plymouth and others), its NetworkManager Wake-on-LAN patch, camera-denoise, kbd-light, and FEX outside Proton (`fex-emu`, for x86 Linux programs and Steam's x86 Linux games), with its guest Mesa.

## Status

Nothing here has been built or booted on hardware. The ebuilds pass `pkgcheck scan`, every patch dry-runs against its pinned source, and the Manifests are generated from the pinned distfiles.

## Bumping

Run `gentoo-aurora/scripts/sync-pins.py` to compare with alarm-aurora. Move the kernel, aura and U-Boot together, then regenerate Manifests with `pkgdev manifest` (or `gentoo-aurora/scripts/manifest-dist.py` without Portage).
