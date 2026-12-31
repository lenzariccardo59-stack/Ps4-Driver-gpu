# ps4-gpu-win-main — PS4 GPU driver for Windows (`ps4gpu`) — v1

An experimental port of the [amdgpu-wddm](https://github.com/D-Ogi/amdgpu-wddm) Windows driver to the GPU of the **PlayStation 4 fat** ("Liverpool": PCI `1002:9922`, AMD GCN2 / GFX7, 2 SE, 18 CU, 4 RB).

This is the **first public release (v1)** of the project.

The project includes:

- the **kernel-mode driver** (`ps4gpu.sys`), built from `amdgpu-wddm` plus `patches/ps4-liverpool.patch`;
- the **user-mode graphics stack**: RADV Vulkan, RadeonSI OpenGL **4.6** (x64 and x86 WOW64), D3D11 and D3D12 through DXVK / vkd3d-proton and the router, the D3D shell and the PS4 UVD path;
- the Windows **INF / catalog / install and uninstall scripts**;
- the **PS4 liverpool kernel patch** (`patches/ps4-liverpool.patch`), which is the actual port: upstream sources are not vendored here, the patch is applied to a clean `amdgpu-wddm` checkout at commit `d58af2be`.

## Tested hardware

This project has been tested **only on a PS4 fat (CUH-12xxx series)**. I do not know if it works on other PS4 models.

I am not responsible for any damage caused by using this software.

## What is in v1

- **Kernel-mode driver for Liverpool**: WDDM port of `amdgpu-wddm` covering display, GPU bring-up, paging, SDMA, interrupt handling, UVD and the Liverpool-specific WDDM path on SDMA1. Target systems: Windows 10 21H2 (build 19044) and Windows 11 24H2, 25H2, 26H2 and newer (build 26100+).
- **Current validation**: stage 0 (display-only) works on the PS4 fat; the Windows 11 stage 8 fix is included in this v1 release but has not been verified on real hardware yet.
- **Windows 11 stage 8 fix**: the CDD shadow allocation stays in the coherent aperture on Windows 11 build 26100 and later (24H2, 25H2, 26H2 and newer).
- **OpenGL 4.6** on both x64 and x86 WOW64.
- **Vulkan (RADV)**, **D3D11 / D3D12** through DXVK / vkd3d-proton, router and D3D shell.
- **Read-only GPU clock and temperature reporting** and **conservative thermal profiles / frame pacing** in the kernel driver; no clock or voltage writes.
- **OpenCL (clvk / clspv) is not included** in v1.

### Windows 11 stage 8 fix (included in v1)

- **Root cause**: on Windows 11 24H2/25H2/26H2+ (build 26100+), `dxgmms2.sys` expects the CDD shadow to be backed by the coherent aperture. The PS4 port forced `request.OsBuild = 0` for Liverpool in `driver/kmd/wddm.c`, overriding the upstream fix and keeping the shadow in local memory. This produced a deterministic `0x1000007E` bugcheck (NULL read in `dxgmms2.sys+0xF209D`).
- **Fix**: the Liverpool override was removed. On build 26100+ the standard CDD shadow receives the E26R v2 resource record and is placed in the aperture (`Resource[2]=1`, CPU readable); on Windows 10 build 19044 the shadow stays in local memory as before.
- **`install.ps1`**: clears the persistent DWM interop switches (`EnableGpuPresentBlit`, `EnableCddDwmInterop`, `InteropClosedReason`, `InteropSession`, `InteropProven`, `InteropUncleanStrikes`) left over from earlier crashed boots, and keeps the existing `UnconfirmedStarts` / full-table reset logic.
- **Not yet verified**: the fix must be tested on the PS4 with Windows 11. If a bugcheck occurs again, collect the new minidump and examine it on another machine (avoid running `kd`/`dumpchk` with symbol download on the same PC).

### Thermal and power policy

The kernel driver reports the GPU clock and temperature as **read-only** information (SAMU SCLK proxy, D18F3xA4 or VMMCALL `PS4T`). It never writes clock or voltage registers.

The `Ps4GpuPowerMode` registry value selects a conservative profile:

| Mode | Name | Temperature limits | Frame pacing |
| --- | --- | --- | --- |
| `0` | prudent (default) | 80 / 75 / 90 °C | 30 fps, floor 20 fps |
| `1` | performance | 85 / 80 / 95 °C | 60 fps, floor 20 fps |
| `2` | silent | 72 / 68 / 85 °C | 30 fps, floor 15 fps |

`set-power.cmd` / `set-power.ps1` change the profile.

## Repository layout

```
patches/ps4-liverpool.patch   Kernel changes against amdgpu-wddm (branch ps4)
build.sh, ci-build.sh         Kernel / whole-package build scripts
run-build.sh                  Regenerates the patch and compiles the kernel
install.ps1, install.cmd      Installer (test signing, driver package, state reset)
uninstall.ps1, uninstall.cmd  Uninstaller
start-stage8.bat              Automatic helper: sets stage 8 and explains the two reboots
set-stage.ps1, set-stage.cmd  Select the driver stage (0 = display only, 8 = full WDDM)
set-power.ps1, set-power.cmd  Select the thermal / power profile (prudent / performance / silent)
ps4gpu.inf, ps4hda.inf        Driver INF files (GPU + HDMI audio)
checkpe.py, crt.c, prefix.h   Build helpers
umd/                          User-mode stack and its patches / build scripts
  patches*/                   Patches for Mesa, RADV, RadeonSI, DXVK, vkd3d-proton
  retail/ps4patch.py          Retail-microcode compatibility in the UMD
  shell/                      D3D11/D3D12 shell and UVD support
  d3d12/                      D3D12 engine / downlevel helpers
  tools/liverpool_caps.py     Liverpool capability tables
licenses/, NOTICE.txt         Third-party notices and license references
```

The kernel driver is not stored as a full source tree in this repository: `patches/ps4-liverpool.patch` adds the PS4 port to an upstream `amdgpu-wddm` checkout. This keeps the repository small and makes the delta against upstream easy to review.

## Installing on the PS4

The release package is distributed as a ZIP containing `install.cmd`, `uninstall.cmd`, `ps4gpu.sys`, the user-mode DLLs and the catalog.

1. Enable test signing if not already done: `bcdedit /set testsigning on`, reboot.
2. Copy the package folder to the PS4 and run `install.cmd` as administrator. It installs the test certificate if present, adds the driver package and forces it onto the GPU. Details are written to `install.log`.
3. Reboot.
4. For full WDDM run `start-stage8.bat` (or `set-stage.cmd 8` / `set-stage.ps1 -Stage 8`), then reboot twice. Stage 0 is display-only and is the safe first check.
5. Set the thermal profile with `set-power.cmd 0` (prudent, default), `1` (performance) or `2` (silent).

The driver logs to the console UART through the hypervisor (`VMMCALL 'PS4L'`), with every line prefixed `ps4gpu: `. A healthy stage 0 start ends with:

```
ps4gpu: liverpool: started, display-only, no register written
```

About a minute after the desktop appears, a confirmed start logs:

```
ps4gpu: liverpool: presents for 60 s, confirming this start
```

To remove the driver run `uninstall.cmd` as administrator and reboot. The GPU returns to Basic Display.

### If the screen stays black

The upstream boot-loop guard is active in its strict form:

- every device start is counted in the registry and flushed to disk before anything else; a start that cannot record its count is refused;
- a start is confirmed automatically after 60 seconds of presents;
- after two unconfirmed starts the driver refuses to load and Windows falls back to Basic Display, so a crashing or hanging start costs at most two boots;
- two sessions in a row that end before 60 seconds also leave two unconfirmed starts: run `install.cmd` again to reset the count.

If Windows does not start normally, boot Safe Mode (after two failed starts: *Advanced options → Startup Settings → Safe Mode*), run `uninstall.cmd`, and reboot.

Re-running `install.cmd` also resets the guard count and the DWM interop switches. If the driver refuses to load after a version/base change (`ps4gpu: state: initialization failed 0xC0000059`), uninstall, reboot, and install again.

One safety refusal is intentional: if Windows assigned a line (not message) interrupt and the previous owner left the GPU interrupt controller enabled, the driver refuses to start (`the GPU interrupt controller is enabled on a line interrupt nobody acknowledges`) because acknowledging it would be a register write on an unacknowledged level interrupt. The preceding log line shows the registers; `-DLIVERPOOL_ALLOW_LINE_IH=1` in `build.sh`'s `FLAGS` overrides this for experiments.

## Building from source

The build is split in two parts: the **kernel driver** (this repository plus an `amdgpu-wddm` checkout) and the **user-mode stack** (Mesa RADV / RadeonSI / GL, DXVK, vkd3d-proton, router, D3D shells). The kernel driver can be built alone; `ci-build.sh` builds everything and produces `out/package/`.

### Build dependencies

**Common tools**

- `git`, `python3`, a POSIX shell (`bash`/`sh`).
- LLVM tools: `clang-cl`, `lld-link`, `llvm-lib`, `llvm-rc`, `llvm-objdump` / `llvm-readobj`.
- For the user-mode Meson builds: Meson 1.x (`< 2`), Ninja, and Python packages `mako`, `MarkupSafe`, `PyYAML`, `packaging`.
- On Debian/Ubuntu, `ci-build.sh` installs these packages if missing: `python3-venv ninja-build bison flex pkg-config llvm lld clang g++-mingw-w64-x86-64-posix g++-mingw-w64-i686-posix mingw-w64-tools glslang-tools`.

**MSVC CRT / Windows SDK (`xwin`)**

The Meson and user-mode scripts need the MSVC CRT and Windows SDK headers/libraries, generated by `xwin` (the user must accept Microsoft's license):

```sh
xwin --accept-license --arch x86_64 splat --output ~/dev/xwin
xwin --accept-license --arch x86    splat --output ~/dev/xwin-x86
```

**Windows Driver Kit / SDK NuGet packages (10.0.26100.0)**

Unpack the 10.0.26100.0 packages under `~/dev/wdk` (or set `WDK`). The scripts expect, in particular:

- `~/dev/wdk/microsoft.windows.wdk.x64/c/Include/10.0.26100.0/`
- `~/dev/wdk/microsoft.windows.sdk.cpp/c/Include/10.0.26100.0/`
- `~/dev/wdk/microsoft.windows.wdk.x64/c/Lib/10.0.26100.0/km/x64/`
- `~/dev/wdk/sdk-um/` (user-mode headers for the UMD builds)

**Source checkouts**

- Kernel: `amdgpu-wddm` from `https://github.com/D-Ogi/amdgpu-wddm`, base commit `d58af2be9cc84e4f09ebdc28d1f7a3573ba4ae9e` (default `~/dev/ref/amdgpu-wddm`, override with `AMDGPU_WDDM`).
- User-mode: Mesa forks (`mesa-amdgpu-wddm` / `NarYuki/mesa-amdgpu-wddm`), DXVK, vkd3d-proton and the amdgpu-wddm shell commit. The exact repositories, branches and commits are listed in `licenses/SOURCES.txt` and in the headers of the scripts under `umd/`; `ci-build.sh` clones/fetches the pinned commits automatically into `~/dev/`.

### Kernel driver

```sh
git clone https://github.com/D-Ogi/amdgpu-wddm ~/dev/ref/amdgpu-wddm
./build.sh --apply      # once: creates branch ps4 = d58af2be + patches/ps4-liverpool.patch
./build.sh              # builds out/ps4gpu.sys and out/package/
./build.sh --kernel-only   # compile and check ps4gpu.sys without packaging
```

`build.sh` refuses to build unless the checkout is on branch `ps4`, based on `d58af2be`, clean, and identical to the patch in this directory. After changing the port in the upstream checkout (commit there, never push), run `./build.sh --patch` to regenerate the patch. `AMDGPU_WDDM` and `WDK` override the two default locations.

On Windows with MSYS2, `run-build.sh` regenerates the patch and runs a kernel-only check using the default paths (edit `PATH`/variables if LLVM or the WDK are installed elsewhere).

The kernel output is `out/ps4gpu.sys`; `build.sh` also runs `checkpe.py` to validate the PE image.

### User-mode stack

The recommended way is the single full build script on Linux:

```sh
bash ci-build.sh
```

`ci-build.sh` downloads `xwin` if missing, creates the Python venv under `~/dev/mesa-wddm/venv`, checks out the pinned repositories under `~/dev/`, applies the patches in `umd/patches*` and `umd/engine-patches/`, builds x64 and x86 variants, and finally calls `./build.sh` to assemble the package.

For manual or incremental builds, each component has its own script under `umd/`. All paths can be overridden with environment variables; common variables are `MESA`, `VENV`, `XWIN`, `XWIN32`, `WDK`, `SUBP`, `OUT` and `AMDGPU_WDDM`. The scripts do not install anything and expect the dependencies above to be already present.

```sh
# Kernel + router (x64 and x86)
./build.sh --apply
./build.sh --kernel-only
ARCH=x64 ./umd/build-router.sh
ARCH=x86 ./umd/build-router.sh

# RADV Vulkan ICD (x64 and x86), then hosted RADV for the D3D12/desktop stack
ARCH=x64 ./umd/build-radv.sh
ARCH=x86 ./umd/build-radv.sh
HOSTED=1 ARCH=x64 MESA=~/dev/mesa-wddm/radv5 OUT=~/dev/mesa-wddm/build5 ./umd/build-radv.sh
HOSTED=1 ARCH=x86 MESA=~/dev/mesa-wddm/radv5 OUT=~/dev/mesa-wddm/build5 ./umd/build-radv.sh

# Desktop UMDs (CPU / Zink / hosted RADV variants)
./umd/build-desktop.sh cpu
./umd/build-desktop.sh radv
./umd/build-desktop.sh zink

# D3D11 / D3D12 shells and D3D12 engine
ARCH=x64 ./umd/shell/build.sh
ARCH=x86 ./umd/shell/build.sh
MESA=~/dev/mesa-wddm/build5/src ./umd/d3d12/build.sh

# RadeonSI D3D10 UMD and OpenGL 4.6 driver (x64 and x86)
ARCH=x64 ./umd/build-radeonsi.sh
ARCH=x86 ./umd/build-radeonsi.sh
ARCH=x64 ./umd/build-gl.sh
ARCH=x86 ./umd/build-gl.sh

# DXVK and vkd3d-proton engines
#   (built with Meson/Ninja from the pinned checkouts, see ci-build.sh and umd/README.md)

# Final package assembly
./build.sh
```

The exact steps, Meson options, patch order and pinned commits used for the release are in `ci-build.sh`; use it as the reference when rebuilding the full package. Script-specific notes are in the headers of each file under `umd/` and in `umd/README.md`.

Release builds leave out every debug and test path. Defining `PS4GPU_DEBUG_ESCAPES` (add `-DPS4GPU_DEBUG_ESCAPES` to the kernel flags in `build.sh`) brings back the raw UVD job escape, the registry switches `Ps4GpuInjectGfxHang`, `Ps4GpuInjectPagingHang`, `Ps4GpuVramLimitMB`, `Ps4GpuPerfLog`, `Ps4GpuPictureDump`, `Ps4GpuPictureNow`, the UVD ring test and diagnostic bits of `Ps4GpuUvd`, and `GuardLog` (kernel log and console UART). Never sign or ship such a build.

### Building for development-kit microcode

The original PS4 port was developed on AMD's development-kit CP microcode (PFP 229, ME 187, CE 122, MEC 421, SDMA 76). That is the most complete configuration and the one games run best on. The release build instead uses the microcode extracted from Orbis at boot (the `PS4F` table described above), which handles some packets differently (`umd/retail/README.md`).

Development-kit microcode is **not** part of this project and must not be redistributed. Only use a copy you obtained yourself and do not share a package containing it.

1. Build the driver with `PS4GPU_KIT_UCODE=1`. The driver then ignores the `PS4F` table and reads eight images from its own directory:

   ```sh
   PS4GPU_KIT_UCODE=1 bash ci-build.sh        # whole package (Linux)
   PS4GPU_KIT_UCODE=1 ./build.sh               # kernel driver + package, UMD DLLs already built
   ```

   The user-mode drivers need no change: the retail fixes in `umd/` are compatible with kit microcode too.
2. Put the eight files next to `install.cmd` in `out/package/`, named `liverpool_pfp.bin`, `liverpool_me.bin`, `liverpool_ce.bin`, `liverpool_mec.bin`, `liverpool_mec2.bin`, `liverpool_rlc.bin`, `liverpool_sdma.bin` and `liverpool_sdma1.bin` (amdgpu layout with their original headers). `install.ps1` copies them to the driver directory.
3. Install as described above. Every image is validated before loading; if one is missing or invalid the GPU stays off (display-only) and the reason is logged (`liverpool: ucode: FAIL ...`).

Never publish a kit-microcode build or sign it with the release certificate.

## OpenGL, Vulkan, Direct3D

- **Vulkan**: RADV with the WDDM2 winsys for Liverpool (`vulkan_radeon.dll`, `vulkan_radeon32.dll`, `radeon_icd.x86_64.json`, `radeon_icd32.json`).
- **OpenGL**: RadeonSI/GL exposed through `ps4gpu_gl.dll` / `ps4gpu_gl32.dll`, **OpenGL 4.6** on both architectures. The Liverpool retail CP microcode lacks `DRAW_(INDEX_)INDIRECT_MULTI`, so `umd/retail/ps4patch.py` decouples the GL caps from `has_draw_indirect_multi` and falls back to single `DRAW_(INDEX_)INDIRECT` packets with a CPU read of `indirect_draw_count` for `ARB_indirect_parameters`.
- **Direct3D 11 / 12**: `amdgpu_wddm_d3d11*.dll`, `amdgpu_wddm_d3d12.dll`, DXVK, vkd3d-proton, the router (`bc250d3d_router*.dll`) and the D3D shell.
- **OpenCL (clvk/clspv)**: not included in v1.

## Licenses and credits

- The kernel patch and every `ps4gpu.sys` built from it are a modified copy of **amdgpu-wddm** and are distributed under the **PolyForm Noncommercial License 1.0.0** (https://polyformproject.org/licenses/noncommercial/1.0.0), noncommercial use only. See `LICENSE-amdgpu-wddm.md` and `NOTICE.txt`.
- Required notices that must travel with every copy of any part of that software, modified or not:

  > Required Notice: Copyright (c) 2026 D-Ogi. Licensed under the PolyForm Noncommercial License 1.0.0 (https://polyformproject.org/licenses/noncommercial/1.0.0).

  > Required Notice: Unofficial community project, not affiliated with or endorsed by AMD, ASRock or Microsoft. Genuine releases are published only by D-Ogi, as source code with signed checksums (see SECURITY.md). Tester pre-releases are binary zips published by D-Ogi on the GitHub releases page of D-Ogi/amdgpu-wddm, with their SHA256 in the release notes and in manifest.json. A binary obtained anywhere else does not come from this project.

- `ps4gpu.sys` is **not** a release of amdgpu-wddm and does not come from D-Ogi.
- The scripts and build helpers in this repository (`crt.c`, `prefix.h`, `checkpe.py`, `build.sh`, `install*.ps1`, `uninstall*.ps1`, `set-stage*.ps1`, `set-power*.ps1`, etc.) are GPL-2.0, like the rest of the `windows/` tree of PS4-EDK2.
- Third-party code keeps its own licenses: AMD MIT-licensed register/clearstate sources inside amdgpu-wddm, Mesa (MIT), RADV/RadeonSI, DXVK (zlib), vkd3d-proton (LGPL-2.1), and the other projects listed in `licenses/` and `licenses/SOURCES.txt`.
- The PS4 kernel port follows the sequences of the MIT-licensed Linux `amdgpu` files (`gmc_v7_0.c`, `cik_ih.c`, `gfx_v7_0.c`, `cik_sdma.c`, `cik.c`, `amdgpu_ucode.h`, `cikd.h`, `asic_reg` headers, `clearstate_ci.h`). `liverpool_clearstate.h` is a verbatim copy of `clearstate_defs.h` + `clearstate_ci.h` with their notices; the rest was written from those sequences and register values. Nothing was taken from the GPL-only PS4 files (`liverpool_smu.c`, `ps4_samu_vm.c`). AMD GPU microcode is not included in this repository.

## Disclaimer

This is an unofficial community project, not affiliated with or endorsed by Sony, AMD, ASRock or Microsoft. It comes with no warranty. Installing a test-signed kernel driver can cause bugchecks, data loss or an unbootable system. **I am not responsible for any damage** to your console, computer, data or software. Use at your own risk.
