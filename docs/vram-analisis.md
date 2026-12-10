# Video memory (VRAM) of AoM Retold on Apple Silicon

Analysis from 2026-12-06 to decide what video memory the `macky-core` DXGI/D3D12 bridge reports to `AoMRT_s.exe` (Steam, buildid `23996698`). Today the bridge reports a **provisional** value: `DedicatedVideoMemory = RAM/2` capped at `recommendedMaxWorkingSetSize` (`macky-core` `7dde855`, `src/render_core/frontends/dxgi/dxgi_device.cpp:60-95`). `QueryVideoMemoryInfo` does not exist yet (`src/x64_recomp/x64_d3d12_bridge.cpp:661`, there is only a slot name).

Markers: **[C]** confirmed with the cited source. **[S]** assumption or inference; it has to be measured. `.text` is ~65 % encrypted, so what follows comes from `.rdata` (strings), the game data and public sources, not from disassembled code.

## 1. What the game reads

Offsets are file offsets in `AoMRT_s.exe`. `W` strings are UTF-16.

| Read | Evidence | Status |
|---|---|---|
| `IDXGIAdapter1::GetDesc1` (dedicated, dedicated system, shared) | `D3D12Manager::createDevice` log at `0x0427f860` "Shared System Mem: %zu", `0x0427f8b0` "Dedicated System Mem: %zu", `0x0427f908` "Dedicated VRAM: %zu", `0x0427f958` "Selected Adapter: %ls", inside the "GPU Adapter Information" block (`0x0427f9a8`). | [C] reads and logs all three fields |
| The engine's own `IDXGIAdapter3::QueryVideoMemoryInfo` | `0x0427ff10` "Tried to query video memory info before the device was created." (`D3D12Manager.cpp`). ImGui debug panel: `0x0427caa8` "Budget: MB: %lld (GB: %.2f)", `0x0427cac8` "Available: MB: %lld …", `0x0427cae8` "Memory (VRAM)". | [C] the engine has its own Budget and Available query (= Budget − CurrentUsage) |
| VRAM dump when creating a resource fails | `D3D12Texture.cpp`: `0x04289c00` "VRAM Information", `0x04289c70` "Available (MB): %d", `0x04289cc0` "Budget (MB): %d"; the same in `D3D12Buffer.cpp` (`0x0428b2f0`-`0x0428b3b0`) after `0x0428b280` "ID3D12Device::CreateBuffer failed". | [C] only for the error log; [S] no retry at lower quality |
| D3D12 Memory Allocator (AMD, D3D12MA) | D3D12MA statistics JSON keys in UTF-16, `0x0428a920`-`0x0428af58`: `BudgetBytes`, `UsageBytes`, `MemoryInfo`, `MemoryPools`, `DEFAULT/UPLOAD/READBACK/CUSTOM`, `CacheCoherentUMA`, `TileBasedRenderer`, `DedicatedVideoMemory`, `SharedSystemMemory`, `"Direct3D 12"`. | [C] the engine links D3D12MA |
| D3D12MA behavior | In the public code, `UpdateBudget` calls `QueryVideoMemoryInfo` for LOCAL and NON_LOCAL and queries again every **30 operations** (`ShouldUpdateBudget`: `m_OperationsSinceBudgetFetch >= 30`). With `IsUMA()` it counts **everything as LOCAL** (`HeapPropertiesToMemorySegmentGroup`). [D3D12MemAlloc.cpp](https://github.com/GPUOpen-LibrariesAndSDKs/D3D12MemoryAllocator/blob/master/src/D3D12MemAlloc.cpp) | [C] for the library; [S] that AoM uses that same version and whether it uses `ALLOCATION_FLAG_WITHIN_BUDGET` |
| Telemetry | `0x040ce148`-`0x040ce1c8`: `VideoScore`, `CPUSpeed`, `AvailableVRAM`, `AvailableRAM`, `DeviceVRAM`, `DeviceRAM`, `InstalledRAM`, `DeviceGPU`, `VideoVendorID`, `VideoDeviceID`, `VideoDriverVersion`. Imports `GlobalMemoryStatusEx`, `GetPhysicallyInstalledSystemMemory`, `K32GetProcessMemoryInfo` (`0x05085956`-`0x05085994`). | [C] it sends them; [S] `AvailableVRAM` = Budget − Usage and `DeviceVRAM` = `DedicatedVideoMemory` |
| Minimum requirements check | `0x0427ff88` "checkMinimumSpec - AdapterInfo not found", `0x0427e560` "Minspec requirements is not fulfilled!", `0x0427f7a8` "Minimum Desired Driver Version: %ls". The registry key `SOFTWARE\Microsoft\DirectX` with `VendorId`, `DeviceId`, `DriverVersion` and `Description` is at `0x04284df0`-`0x04284e78`. | [C] exists; [S] "AdapterInfo" comes from that registry key and compares the driver version, not the VRAM |
| AMD AGS / NVAPI | Imports `agsInitialize` and `agsCheckDriverVersion` (`0x05088208`); `nvapi64.dll`, `nvapi_QueryInterface` (`0x03f90b60`-`0x03f90bc0`). | [C] driver version only; with an Apple vendor, AGS and NVAPI do not apply |
| `D3DKMTQueryAdapterInfo` / `EnumAdapters2/3` | `0x03f90fa8`-`0x03f90fd8`, next to `SetupDi*`, `DriverSupportModules`, `UserModeDriverName` and `OpenGLDriverName`. | [S] it is a walk over the driver modules (anti-tamper or NVAPI), not a VRAM read |
| `SetVideoMemoryReservation` | No string (it is a COM method). | [S] unknown whether it is called |

### Decisions that depend on those reads

- **Texture quality, 3 levels.** `Settings.xaml` (in `game/ui/UI.bar`, line 1303) binds `TextureQualityDropdown` to `Options.OptionGrfxTextureQuality` with Low, Medium and High. The default is `2`, High (`game/config/DefaultProfile.xml:166`). [C]
- **Support flags.** The view model exposes `IsMediumTextureQualitySupported` (`0x04722898`) and `IsHighTextureQualitySupported` (`0x04722830`). The XAML does not bind them, so the code applies them. [C] they exist. [S] they depend on the VRAM (on `DedicatedVideoMemory` or on the Budget) with unknown thresholds. This is the decision most likely to change with the reported number.
- **How the quality is applied.** Mips are dropped at load time. The console commands `setDropDefaultMips` and `setDropTerrainMips` (`0x041115a0`, `0x041114f0`) exist, as do the legacy options `optiongrfxskipmipmaplvls` and `optiongrfxlowtextures` (`DefaultProfile.xml:56-57`). [C] they exist. [S] Low/Medium/High equals dropping 2/1/0 mips.
- **No streaming pool.** There are no strings for a streaming pool, residency (`MakeResident`, `Evict`, residency manager) or a texture memory cap. The only ones that say "budget" are from PopcornFX (`CProjectSettingsBudgets`, `0x042ad4c8`), budgets for its editor and not the runtime. The same goes for "Cannot allocate more than 4Gb of GPU memory" (`0x042a85e0`), which is a PopcornFX per-buffer cap. [S] AoM loads textures in full (minus dropped mips) and **does not react live** to the Budget going down.
- **Auto-detection (first launch).** `hardware_score.xml` (`game/data/Data.bar`, `alz4` compressed, 280 B) has these thresholds:
  - **GPU:** verylow 0, low 5000, medium 20000, high 35000, veryhigh 50000, ultrahigh −1.
  - **CPU:** verylow −1, low 2000, medium 3000, high 3500, veryhigh 4000, ultrahigh −1.

  The `GraphicsAutoDetect` telemetry reports `GPU_Performance`, `CPU_Performance`, `GPU_Quality` and `CPU_Quality` (`0x040d3118`-`0x040d3158`). [C] the thresholds. [S] The CPU score is MHz (`CPUSpeed`). Where the GPU score comes from **is unknown**: it does not look like VRAM in MB, because 50 000 MB makes no sense. It may come from a mini-benchmark or a per-GPU table.
- **Heavy graphics warning.** `OptionHeavyGrfxWarning` (`DefaultProfile.xml:274`, `0x040f2b90`). [S] it is the "settings too high" support warning.
- **Refusing to start.** [C] Only for shader model, `WaveOps`/`Int64ShaderOps` or minspec (`0x0427e250`, `0x0427df40`, `0x0427e060`, `0x0427e560`). There is no string that refuses startup for low VRAM.

### What the game loads

- **Textures:** DDT format (`RTS4`) up to **4096×4096** with 11-13 mips. Example: `titan_cerberus_mata_BaseColor.ddt` is 4096², weighs 22.4 MB and has `0x0b` in the header. In `ArtGreekTextures.bar` (2 065 textures, 3.2 GB, uncompressed) the median is 0.7 MB and the p90 2.8 MB. [C]
- **Total on disk:** 29 GB in `game/art`, about 2-3.7 GB of textures per civilization (`ArtTerrainTextures.bar` 3.66 GB). A match only loads a subset: the civilizations present, terrain, nature and shared. [C] sizes; [S] the subset.
- **4K UI:** `UI4K.bar` and `UITextureCache4K.bar` with `IsUltraHDAssetsAvailable` / `OptionEnableUltraHDUIAssets`. [S] depends on resolution or installation, not on VRAM.
- **No separate high-resolution "Ultra textures".** High is already the maximum.

## 2. Official requirements

Source: [Steam appdetails 1934680](https://store.steampowered.com/api/appdetails?appids=1934680&cc=us&l=english). The store page does not mention 4K or Ultra textures.

| | Minimum | Recommended |
|---|---|---|
| RAM | 8 GB | 16 GB |
| GPU | GTX 645 (1-2 GB), **Radeon Vega 8 or Iris Graphics 550 (integrated, shared memory)** | GTX 970 (4 GB) or RX 570 (4/8 GB) |
| API | DirectX 12 | DirectX 12 |

ComputerBase ([test, page 2](https://www.computerbase.de/2024-09/age-of-mythology-retold-benchmark-test/2/)) concludes that VRAM consumption is low: more than 8 GB only at 3840×2160 with ray tracing, where 10 GB helps, and 6 GB is enough at lower resolutions without ray tracing. The game has no desktop presets; presets only appear on console (`ConsoleGraphicsPresets`, hidden on desktop, `Settings.xaml:1274`). [C]

**Consequence:** the official minimum already includes integrated GPUs (UMA). The engine was tested with adapters with little dedicated VRAM and a lot of shared memory, which is the Apple Silicon case. Reporting something consistent with an integrated GPU is faithful to the original.

## 3. Sims, Forza and why AoM is different

- **Sims 2 (D3D9, 32-bit).** Reads the VRAM via DxDiag and probes by creating textures until `D3DERR_OUTOFVIDEOMEMORY`. It needed a finite budget and avoiding the 2 GB overflow in `int` (`macky-core/docs/sintomas.md:69,70,90`). AoM is x64: it logs the VRAM with `%zu` and does not probe, so none of that applies.
- **Forza / VIvid / MetalHorizon (D3D12).** VIvid suggests `recommendedMaxWorkingSetSize` minus the title's memory, with a floor of 1 536 MiB, and MetalHorizon uses 3/8 of the RAM (`macky-core/docs/vivid-estudio.md:29,325`). VIvid ran out of memory on 16 GB Macs: 8.5 GB of texture copies over 1.7 GB of distinct ones (`vivid-estudio.md:70`). That problem comes from VIvid **copying** console textures; our bridge uses the D3D12 resources directly and does not duplicate.
- **Why AoM is different.**
  - It asks for little VRAM (≤ 8 GB even at 4K).
  - It picks texture quality once, by levels (dropping mips), and has no streaming that adapts to the Budget.
  - Its official minimum is already UMA.

  What matters is: (a) not locking it out of High quality because of a low number, (b) that Dedicated, Shared and Budget are consistent with `UMA = 1`, which the bridge already declares in `CheckFeatureSupport(ARCHITECTURE/ARCHITECTURE1)` (`x64_d3d12_bridge.cpp:1676-1718`), and (c) not inflating a Budget that the real RAM cannot sustain together with the CPU.

## 4. Apple Silicon reality

- **Unified memory.** CPU and GPU share the same physical RAM. With `UMA = TRUE`, Microsoft defines `D3D12_MEMORY_POOL_L0` and `DXGI_MEMORY_SEGMENT_GROUP_LOCAL` as the **same memory**, and L1 does not exist ([D3D12_MEMORY_POOL](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ne-d3d12-d3d12_memory_pool)). [C] So on UMA the Budget that counts is LOCAL's. The current comment in `include/macky/dxgi/dxgi_device.hpp:29-31` (LOCAL = dedicated, NON_LOCAL = shared) is the model of a discrete GPU and **does not fit** `UMA = 1`.
- **`recommendedMaxWorkingSetSize`.** Apple defines it as what the GPU can allocate without affecting performance. Measured:
  - 24 GB (M4 Pro): 19.07 GB (79 %).
  - 16 GB (M2 Pro): 12 124 MiB (`vivid-estudio.md:70`).
  - 16 GB (another): ~10.7 GiB (`dxgi_device.hpp:26`).

  For other sizes it is estimated at between 2/3 and 3/4 of the RAM. [C] the three measured values; [S] the rest.
- **`MTLDevice.currentAllocatedSize`.** The process's GPU bytes. It is the correct source for `CurrentUsage` (LOCAL). `phys_footprint` is the whole process (CPU + GPU) and is used to compute the headroom. `virtual_size` is no good: MetalHorizon showed "87 GB / 32 GB" (`dxgi_device.hpp:31`). [C]
- **CPU RAM of the game itself plus the translator.** [S] On Windows 16 GB of system RAM is recommended. We estimate 4-5 GB for the AoM process (simulation, FMOD audio, Noesis UI, 146 MB of `simdata.xml` data and `proto.xml`) plus ~0.5-1 GB for `X64HybridExecutor` and the ARM64 cache (~60 MB of translated `.text`). macOS needs ~3 GB reserved. Total without GPU: **~8 GB**. This has to be measured.
- **If it thinks it has more VRAM than fits:** it picks High and loads all textures. If GPU + CPU exceed physical RAM, macOS compresses and pages to disk, and resources a command list uses cannot be paged out while it runs. Result: long stutters and, in the worst case, the GPU hangs or the system kills the process. AoM frees nothing when it sees Budget < Usage. [S]
- **If it thinks it has less:** Medium or High get locked (`IsHigh/IsMediumTextureQualitySupported`) and textures look blurry for no reason. Given how much AoM uses (≤ 6 GB at 1440p), that is pure loss on any Mac with 16 GB or more. [S]

## 5. Dynamic budget

- **[C]** D3D12MA queries the Budget every 30 operations and the engine reads it for the panel, telemetry and error logs.
- **[S]** There is no sign that AoM frees memory when `CurrentUsage > Budget`: there is no residency or streaming. If it uses D3D12MA's `ALLOCATION_FLAG_WITHIN_BUDGET`, a Budget below usage would make **allocations fail** (`E_OUTOFMEMORY`) and the game would end up in the "VRAM Information" dump.
- **Decision:** the Budget moves with real memory, but **never drops below `CurrentUsage` + 256 MiB** nor below the reported dedicated memory. Lowering the Budget does not take memory away from a game that does not react; it only risks failures. macOS memory pressure is logged, not passed to the game as a penalty.

## 6. Recommendation

### Formula

Definitions:

- `WS` = `recommendedMaxWorkingSetSize`, measured at runtime.
- `RAM` = `hw.memsize`.
- `GiB` = 2^30 bytes.

```
Dedicated  = clamp(RAM − 8 GiB,  2 GiB,  min(16 GiB, WS − 2 GiB))   (− 32 MiB if it lands on an exact power of 2, as today)
Shared     = WS − Dedicated
DedicatedSystemMemory = 0

QueryVideoMemoryInfo(LOCAL):
  CurrentUsage = MTLDevice.currentAllocatedSize
  Budget       = clamp(RAM − 3 GiB − cpu_proceso,  max(Dedicated, CurrentUsage + 256 MiB),  WS)
                 cpu_proceso = phys_footprint − currentAllocatedSize  (recomputed on every call)
  AvailableForReservation = Budget;  CurrentReservation = the last value requested via SetVideoMemoryReservation (S_OK, no effect)
QueryVideoMemoryInfo(NON_LOCAL): all 0 (UMA: L1 does not exist)
```

**Why this formula (and not RAM/2 or WS − process):**

1. **`RAM − 8 GiB`** reserves what macOS, the game's CPU side and the translator really use, so the VRAM number is memory that is actually free for the GPU. RAM/2 is too much at 16 GB (8 GiB with no real headroom) and too little at 24 GB (12 versus the possible 16).
2. **2 GiB floor.** Equals the official minimum (2 GB GTX 645) and keeps Medium quality available on 8 GB Macs.
3. **16 GiB cap.** AoM never asks for more than ~10 GB (4K with ray tracing), so going past 16 gives no quality and pushes the engine to numbers that were never tested on PC. It is the figure of an RTX 4080 or RX 7800 XT.
4. **`WS − 2 GiB`** keeps the shared part (Shared) above 0 and prevents the dedicated part alone from filling the working set.
5. **The LOCAL Budget reflects the whole pool** because the bridge declares `UMA = 1` and on UMA LOCAL is system RAM, which is what a Vega 8 or an Iris sees on Windows. It never drops below current usage (see §5).
6. **It follows the org rule:** real Apple GPU (`0x106B`), consistent numbers across `GetDesc1`, `QueryVideoMemoryInfo` and `ARCHITECTURE`, and nothing faked: every reported byte exists on the machine.

### Table by RAM size

Values in GiB. `WS` measured where indicated; the rest is estimated (~3/4 of RAM, or 2/3 at 8 GB). The Budget is the initial one, with `cpu_proceso` ≈ 5 GiB [S]. The enabled quality is [S]: it assumes thresholds of ~2 GB for Medium and ~4 GB for High, taken from the minimum (1-2 GB) and the recommended (4 GB GTX 970).

| RAM | WS | Dedicated | Shared | Initial LOCAL Budget | Texture quality it enables | Playability note |
|---|---|---|---|---|---|---|
| 8 GB | ~5.3 (est.) | 2.0 | ~3.3 | 2.0 (floor) | Medium | Below recommended. 1080p, no ray tracing; High may page. |
| 16 GB | 10.7-11.8 (meas.) | 8.0 | ~2.7-3.8 | 8.0 | High | High at 1080p-1440p fits (≤ 6 GB). Watch paging at 4K. |
| 18 GB | ~13.5 | 10.0 | ~3.5 | 10.0 | High | — |
| 24 GB | 19.07 (meas.) | 16.0 | 3.07 | 16.0 | High | Reference Mac (M4 Pro). Ample headroom. |
| 32 GB | ~24 | 16.0 | ~8 | ~24 (= WS) | High | — |
| 36 GB | ~27 | 16.0 | ~11 | ~27 | High | — |
| 48 GB | ~36 | 16.0 | ~20 | ~36 | High | — |
| 64 GB | ~48 | 16.0 | ~32 | ~48 | High | — |
| 128 GB | ~96 | 16.0 | ~80 | ~96 | High | — |

Difference from the provisional value (RAM/2): at 16 GB it is the same (8 GiB). At 24 GB it goes up from 12 to 16. From 32 GB on, dedicated stays at 16 instead of growing without a cap. At 8 GB it goes down from 4 to 2, so High is not chosen where it does not fit. The big change is in `QueryVideoMemoryInfo`: LOCAL = the whole UMA pool and NON_LOCAL = 0.

## 6b. Resolution: which display AoM should see

Today `IDXGIOutput` reports the display's native modes (for example 3600×2338 on the 14" MacBook Pro). In Sims 2 the rule is "virtual desktop = window, with its display's aspect ratio".

### What the game does

- **Only windowed or borderless window, no exclusive fullscreen.** [C]
  - `Settings.xaml:1183-1189` (`DisplayModeDropdown`) has only `STR_SW_WINDOWED` (0) and `STR_SW_BORDERLESS` (1), bound to `Options.OptionGrfxWindowMode`.
  - The default is `optiongrfxwindowmode = 1`, borderless (`DefaultProfile.xml:51`).
  - The exe does not import `ChangeDisplaySettings*` or `EnumDisplaySettings*`: it never changes the desktop mode. [C, by absence from the import table]
- **Size of the borderless window.**
  - It imports `MonitorFromWindow`, `GetMonitorInfoW`, `GetDpiForMonitor`, `SetProcessDpiAwareness`, `GetClientRect`, `SetWindowPos` and `AdjustWindowRect(Ex)` (`0x05087ada`, `0x05087aee`, `0x0429b188`, `0x0429b0f8`). [C]
  - It ignores the profile's `optiongrfxres = "1024 x 768"` (`DefaultProfile.xml:50`), which only applies in windowed mode. [S]
  - **[S]** In borderless mode, the window takes the monitor rectangle (`rcMonitor`) in physical pixels, because it declares itself DPI-aware. The default resolution is therefore **that of the current desktop**, not the highest in the list nor a preset.
- **The size list only exists in windowed mode.** `WindowSize` (`AvailableWindowSizes`, `Settings.xaml:1192-1210`) is only visible when `IsWindowedMode` is true. [C] [S] The list comes from the `IDXGIOutput::GetDisplayModeList` modes or from sizes smaller than the monitor. This has to be confirmed with the `EnumOutputs` log.
- **Render scale.**
  - There is a `ResolutionScale` combo (`AvailableResolutionScales`, `Settings.xaml:1213-1239`). It is disabled if the antialiasing is FSR. [C]
  - The profile has `OptionGrfxResolutionScale = 1.0` and `OptionGrfxSuperSample = 1.0`, with supersampling separate (`DefaultProfile.xml:159-160`). [C]
- **Upscalers.**
  - **FSR 2:** antialiasing offers None, FXAA, TAA and FSR (`Settings.xaml:1548-1568`), with Quality, Balanced, Performance and Ultra Performance modes (`:1645-1652`). The exe has FSR 2 statically linked: `ffxFsr2ContextCreate`, `ffxFsr2GetRenderResolutionFromQualityMode`, `ffxFsr2GetInterfaceDX12` (`0x05082064`-`0x0508215d`). [C]
  - **DLSS:** commented out in the XAML ("DISABLED until we have time to implement it", `:1561-1566`) and `nvngx` is not installed. [C]
  - **XeSS:** does not appear. [C]
  - **Defaults:** `OptionAntiAliasing = 0` (no antialiasing), `OptionFSR = true` and `OptionFSRQuality = 0` (`DefaultProfile.xml:204,220-221`). [C]
- **UI.**
  - There is a 4K UI with `UI4K.bar` and `UITextureCache4K.bar`, enabled with `IsUltraHDAssetsAvailable` / `OptionEnableUltraHDUIAssets`, plus `OptionUIHudScale` (`DefaultProfile.xml:70,175`). [C]
  - [S] The UI (Noesis) is drawn at the output resolution. Render scale and FSR only lower the 3D scene.

### How it combines with VRAM

[S] Render targets grow with render pixels. With a G-buffer, TAA/FSR 2 and post-processing, about 100-150 bytes per pixel give these figures:

| Display | Pixels | Render targets |
|---|---|---|
| 3024×1964 | 5.9 MP | ~0.6-0.9 GB |
| 3456×2234 | 7.7 MP | ~0.8-1.2 GB |
| 3840×2160 | 8.3 MP | ~0.8-1.2 GB |
| 5120×2880 | 14.7 MP | ~1.5-2.2 GB |

Textures do not depend on resolution, except the 4K UI. ComputerBase puts the ceiling at ≤ 8 GB at 4K without ray tracing (§2).

Everything fits in the dedicated memory of §6 on any Mac with 16 GB or more. At 8 GB, a 5K display at scale 1.0 eats half of the 2 GiB floor. On Apple Silicon the real limit at those resolutions is GPU performance, not memory. For that the game already ships its own render scale and FSR 2.

### Recommendation

**The Windows virtual desktop is the display the window is on, at the panel's native resolution in pixels.**

- **Current mode**, which is the same value in `IDXGIOutput::GetDesc`, in `DesktopCoordinates` and in the `rcMonitor` of `GetMonitorInfoW`: the panel's native mode in pixels (native `CGDisplayMode`, `pixelWidth` × `pixelHeight`).
  - Not macOS's scaled backing store: 3600×2338 in "More Space" on the 14" is larger than the 3024×1964 panel and is rendered only to be scaled down.
  - Not the resolution in points either.
- **`GetDpiForMonitor`:** 96 × `backingScaleFactor`, i.e. 192 on Retina, so the UI and `OptionUIHudScale` scale as on a Windows laptop at 200 %.
- **Mode list** (`GetDisplayModeList`):
  - The native mode first.
  - Then the HiDPI and scaled modes macOS offers for that display, in pixels, with the panel's aspect ratio, from largest to smallest.
  - Plus 1920×1080 and 1280×720, only if the aspect ratio is 16:9.
  - All at the real refresh rate (60/120 Hz ProMotion).
  - Nothing larger than native.

  That list only feeds the windowed-mode sizes.
- **The game does not get any "downgraded" mode to gain performance.** The lever is the render scale or FSR 2 in the game's own menu, which keeps the UI sharp at native resolution and lowers only the 3D scene. That is fidelity to the original. Lying with the desktop resolution would leave the UI blurry and Noesis with a different aspect ratio.
- **Windowed mode:** same as the Sims 2 rule, the macOS window is the "monitor" at client size, and the virtual desktop keeps the display's aspect ratio.

| Display | Reported current mode | List (largest to smallest) | Suggestion in the game menu (not forced) |
|---|---|---|---|
| MacBook Pro 14" (3024×1964 panel, 120 Hz) | 3024×1964 | 3024×1964, 2560×1662\*, 2048×1330\*, 1512×982 | FSR 2 Quality or scale ~0.75 |
| MacBook Pro 16" (3456×2234 panel, 120 Hz) | 3456×2234 | 3456×2234, 2992×1934\*, 2560×1654\*, 1728×1117 | FSR 2 Quality or Balanced |
| 4K monitor (3840×2160) | 3840×2160 | 3840×2160, 2560×1440, 1920×1080, 1280×720 | FSR 2 Quality |
| 5K monitor (5120×2880) | 5120×2880 | 5120×2880, 3840×2160, 2560×1440, 1920×1080, 1280×720 | FSR 2 Balanced or Performance; on 8 GB Macs, scale ≤ 0.67 |

\* Example values. The real ones come from `CGDisplayCopyAllDisplayModes` with `kCGDisplayShowDuplicateLowResolutionModes`. [S]

**Why the native panel and not the backing store or the window in points:**

- Rendering above the panel is wasted work.
- Reporting points (1512×982) would leave the 4K UI and Noesis text at half resolution on a Retina display, worse than on Windows.
- With native, AoM sees the same as on a high-density Windows laptop, and its own render scale and FSR 2 provide the playability.

**What to measure:**

1. Whether in borderless mode it calls `EnumOutputs`/`GetDisplayModeList` or only `GetMonitorInfoW` (caller RIP).
2. The swapchain size it creates by default.
3. What `AvailableWindowSizes` and `AvailableResolutionScales` contain.
4. Frames per second in 1v1 and 4v4 at 1.0, 0.75 and FSR 2 Quality on the 14" and on 5K.
5. `currentAllocatedSize` at each resolution, to pin down the assumed bytes per pixel.

## 7. What to measure on the first real run

What the bridge should log:

1. **Every call to `GetDesc`, `GetDesc1`, `GetDesc3` and `QueryVideoMemoryInfo`:** segment group, returned values, caller RIP and count per second. Confirms who reads what and how often (D3D12MA's 30 operations?).
2. **`SetVideoMemoryReservation`** (arguments) and whether `RegisterVideoMemoryBudgetChangeNotificationEvent` is called.
3. **`CheckFeatureSupport(ARCHITECTURE/ARCHITECTURE1)`** and what we returned.
4. **Every second:**
   - `currentAllocatedSize`, `phys_footprint` and the derived `cpu_proceso`;
   - memory pressure events (`DISPATCH_SOURCE_TYPE_MEMORYPRESSURE`);
   - `pageouts` and `swapouts` from `vm_stat`.

   This pins down the assumed 8 GiB reserve and 5 GiB of CPU.
5. **Totals per heap type** (`CreateCommittedResource`/`CreateHeap`: DEFAULT, UPLOAD, READBACK) in the menu, a 1v1 match and a 4v4 match with 8 civilizations, at Low/Medium/High. That gives the real consumption per quality.
6. **What the game prints:**
   - "GPU Adapter Information" (Dedicated, Shared, Selected Adapter);
   - "VRAM Information" if it appears;
   - "checkMinimumSpec - AdapterInfo not found" or "Minspec requirements is not fulfilled". **Risk:** with an Apple vendor and no keys in `SOFTWARE\Microsoft\DirectX` in the emulated registry, `DriverVersion` may be missing and it may fall into that path.
7. **First-launch auto-detection:** the `OptionGrfxTextureQuality` and other `OptionGrfx*` values the game writes into the user profile, and whether Medium or High show up disabled in the menu.
8. **Threshold sweep:** with `MACKY_DXGI_DEDICATED_MB` at 1024, 1536, 2048, 3072, 4096 and 6144, note when Medium and High get enabled. This confirms or rules out that the flags depend on the dedicated memory. Repeat fixing the Budget (new variable, e.g. `MACKY_DXGI_BUDGET_MB`) to see whether they depend on the Budget.
9. **Reaction to the Budget:** force a Budget below `CurrentUsage` mid-match and see whether usage drops (not expected) or `E_OUTOFMEMORY` appears (which would indicate `WITHIN_BUDGET`).

## 8. Confirmed versus assumed

**Confirmed:**

- The game reads `GetDesc1` (dedicated, dedicated system and shared) and logs it.
- It has its own Budget and Available query.
- It links D3D12MA, which on UMA counts everything as LOCAL and refreshes the Budget every 30 operations.
- Telemetry: `AvailableVRAM` and `DeviceVRAM`.
- There are 3 texture levels, with High by default and `IsMedium/IsHighTextureQualitySupported` flags.
- It drops mips (`setDropDefaultMips`/`setDropTerrainMips`).
- The `hardware_score.xml` thresholds.
- Textures up to 4096² and 29 GB of art.
- Steam requirements (the minimum includes integrated GPUs).
- ComputerBase measures ≤ 8 GB except 4K with ray tracing.
- On UMA, LOCAL = L0 = system RAM (Microsoft).
- The bridge already declares `UMA = 1`.
- `WS` at 24 GB = 19.07 GB.

**Assumed (still to measure):**

- That the quality flags depend on VRAM, and with which thresholds (~2/~4 GB).
- That Low/Medium/High equal dropping 2/1/0 mips.
- That there is no streaming and no reaction to a lower Budget.
- The source of the auto-detection GPU score.
- ~5 GiB of process CPU and 3 GiB for macOS.
- `WS` for 8, 18, 32, 36, 48, 64 and 128 GB.
- Whether it uses `SetVideoMemoryReservation` or `WITHIN_BUDGET`.
- That "AdapterInfo" comes from the DirectX registry key.
