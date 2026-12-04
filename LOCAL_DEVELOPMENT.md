# Local development baseline

The local `main` branch includes the verified host compatibility work and a
CMake modernization for all active components of the selected RV1106 target.
This baseline is being proposed into the contributor's public fork,
`tc25898/luckfox-pico`, for project review. It is separate from the
LuckfoxTECH upstream contributions listed below.

## Published commits

The following commits are merged into local `main` with their original
identities preserved. Their PR branches have not been amended or rebased:

- `85e339a1e33c0cc29d18525afc7e659028b33d7a`: board e2fsprogs compatibility,
  published in Luckfox PR #379.
- `e040f1e0609bd69f979d260009c5d7f07ce27f89`: vendor CMake compatibility,
  published in Luckfox PR #380, withdrawn (closed without merging) on
  October 22, 2026 in favor of direct CMake modernization. PR #379 remains open.

## Local CMake modernization

All seven CMake components exercised by the selected RV1106 Pico Pi build
now declare `cmake_minimum_required(VERSION 3.16...4.2)`. The syntax requires
CMake 3.16 and selects policies through 4.2. `project/build.sh` no longer
supplies a global policy-minimum workaround. An explicitly exported
`CMAKE_POLICY_VERSION_MINIMUM` is still inherited normally.

- The common algorithm root has an explicit `project()` declaration.
- RV1106 camera and ISP demo include paths, link paths, and definitions
  are scoped to their executable targets, with private link libraries.
- IVE scopes its sample includes and links to the target and installs it
  using `install(TARGETS ...)`.
- Rockit compiler flags and definitions use their respective CMake commands.
- Camera build-type comparisons handle an empty value. ISP uses a string
  comparison for its operating system and removes a redundant policy setting.

On October 22, 2026, all seven components were configured, built, and
installed from empty build directories using CMake 4.2.3 and the SDK's ARM
GCC 8.3 toolchain. Modernized builds had no policy override in the environment
or cache. Options matched the existing RV1106 configuration: Release,
except for the ISP demo's MinSizeRel configuration.

Compared with fresh baseline builds using the previous CMake files:

| Component | Outputs checked | Result |
| --- | ---: | --- |
| common_algorithm | 42 installed files | Identical contents and permissions |
| IVA | 11 installed files | Identical contents and permissions |
| IVE | 10 installed files | Identical contents and permissions |
| Rockit MPI | 67 installed files | Identical contents and permissions |
| rkfsmk | 2 installed files | Identical contents and permissions |
| RV1106 rkipc | 13 installed files | Identical contents and permissions |
| RV1106 ISP demo | 1 executable | 44 identical object files; identical shared-library dependencies |

The ISP executable's runtime search path differs: it embeds the temporary
build directory and no longer includes an accidental source-directory entry
caused by empty arguments to directory-level `link_directories()`. After
accounting for these path differences, its link commands match.

Temporary comparison builds, logs, options, harness, and previous SDK CMake
build directories are under `/tmp/luckfox-cmake-expansion/` and may disappear
on reboot. The comparison summary is also documented in the neighboring
backyard-defense repository's `docs/luckfox-cmake-modernization.md`.

These checks cover the selected RV1106 build. Other boards, optional TGI and
algorithm examples, RGA samples, bundled third-party sources, MCU builds,
other build types, and older CMake versions remain unverified. Their CMake
files were left unchanged during this expansion.
Some separately built legacy projects may need an explicit policy override.
Device boot and hardware operation require separate testing.

## Full SDK integration result

The subsequent full `./build.sh` command exited with status 0 and completed
`build_all`, `build_firmware`, `build_updateimg`, `build_save`, and
`build_allsave`. The selected CMake build directories and cached package
outputs were moved aside to force fresh configuration and compilation.
ISP's prebuilt libraries were retained and its demo build directory was
refreshed. Other SDK stages used their normal incremental state.

All seven resulting CMake caches contain no policy-minimum override. The
log contains no CMake errors or deprecation warnings; existing warnings
about unused generic options supplied by SDK wrappers remain.

- Log: `~/luckfox-cmake-modernization-build.log`
- Firmware: `output/image/update.img` (478,310,986 bytes)
- Release: `IMAGE/IPC_EMMC_BUILDROOT_RV1106_LUCKFOX_PICO_PI_20261022.1633_RELEASE_TEST/`

No hardware was flashed or tested.

## Preserved Buildroot fixes

`sysdrv/tools/board/buildroot/local-host-compat.patch` holds the Buildroot
recipe fixes needed to build the host tools with a current host compiler.
`sysdrv/Makefile` applies it whenever it extracts the bundled Buildroot
archive, so a fresh tree (new clone or version bump) needs no manual step.
A tree extracted before that automation must be patched once by hand:

```sh
cd sysdrv/source/buildroot/buildroot-2023.02.11
patch -p1 < ../../../tools/board/buildroot/local-host-compat.patch
```

Changing package recipes in a partially built tree may require package
reconfiguration or re-extraction.

## Repeat builds

`sync-board-files.sh` and `post_overlay` remove patches and overlay files
that an earlier build copied and the current SDK no longer provides, and
rebuild busybox, bluez5_utils and mpv when their patches or BusyBox config
change. They only know files recorded since that change, so a tree built
before it needs one clean build:

```sh
make -C sysdrv buildroot_clean   # re-extracted and rebuilt (about an hour)
./build.sh clean rootfs          # persistent packaging rootfs
```

Firmware archives under `IMAGE/` (about 1 GiB per build) are not removed
automatically; delete old ones by hand.

After changing the Buildroot version, the new version extracts into a fresh
directory, but the rootfs outputs are not versioned: run
`./build.sh clean rootfs` once before the first SDK build, so files from the
old version do not survive. That build creates the new staging sysroot;
build it before staging the backyard-defense application against it (see
its deployment docs).

## Generated outputs

The existing rebuilt hostapd, hostapd_cli, and librkwifibt.so outputs are
recorded in a separate local commit from the source changes. Firmware images
and large generated SDK directories remain ignored. No remote branch was
pushed as part of this local consolidation.

## Review workflow

This first baseline PR intentionally collects the initial build fixes,
CMake modernization, generated Wi-Fi outputs, and validation notes together.
Future changes use task branches and focused PRs against this fork's `main`.
Contributions to LuckfoxTECH remain separate decisions. The application
source and project tracking live in the private `backyard-defense` repository.

## Wi-Fi build profile (Pico Pi)

`LF_NETWORK_PROFILE=portal|luckfox` selects firmware networking at **build time**.
An unset profile defaults to `luckfox`. Use `LF_NETWORK_PROFILE=portal ./build.sh`
to build the phone setup image.

- `portal`: generate an empty WPA config and install the Portal-specific
  init override. Deploy the matching Backyard Defense application for the
  phone setup portal.
- `luckfox`: generate the preset SSID/PSK and keep the vendor init scripts.

Both Pico Pi profiles require the S41dhcpcd service. The installed
dhcpcd.conf assigns wlan0 and eth0 to dhcpcd and excludes tailscale0, usb0
and wwan0; simcom-cm has its own udhcpc on wwan0. This describes intended
interface ownership, not a device-verified claim about vendor DHCP invocations.

Do not assume /etc or old /data profiles migrate across these two image
policies. The Wi-Fi object is rebuilt when switching profiles; rebuild the
rootfs when switching back to portal so the dhcpcd init service is present.
The OEM boot script selects Ethernet DHCP behavior from the installed network
profile. Use USB/ADB recovery and verify DHCP ownership on both interfaces.
Full firmware boot/AP/rollback tests remain required.
