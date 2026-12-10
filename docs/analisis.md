# Analysis of the original: Age of Mythology: Retold (aomretold-mac)

Read-only analysis of the user's Steam copy at `/Volumes/Teban SD/SteamLibrary/steamapps/common/Age of Mythology Retold` (AppID `1934680`, manifest `appmanifest_1934680.acf`). No game file was modified.

> **Note on files modified by a previous session in the game folder:** `BugSplat64.dll` (19 KB, 25-Nov-2026), `TestWebClient.exe` (15.8 KB, 23-Nov-2026), `XboxLogin` (arm64) and `WebView2Loader.dll` (x86 at the root) belong to the earlier CrossOver patch; the originals are in `BugSplat64_orig.dll` and `TestWebClient.exe.orig`. `AoMRT_s.exe` is 100 % intact (Authenticode SHA-256 verified against the Microsoft Corporation signature).

---

## 1. Identity

| Field | Value | Evidence |
|---|---|---|
| Game and edition | *Age of Mythology: Retold* (Steam) | `appmanifest_1934680.acf` |
| Store and version | Steam AppID `1934680`, buildid `23996698`, depot `1934681`, version `100.19.17020.0`, built `2026-07-01 04:48:23 UTC` (~36.6 GB) | `appmanifest_1934680.acf`, COFF header and `VS_FIXEDFILEINFO` |
| Main executable(s) | `AoMRT_s.exe` (91 081 056 B, ~87 MB). Helpers: `BattleServer.exe` (3.8 MB), `TestWebClient.exe.orig` (.NET), `AOEURLHelper.exe`, `AoEURLInstaller_Steam.exe`, `BsSndRpt64.exe` | `ls -la`, `rabin2 -I` |
| Architecture (x86 / x64) | **x64** (PE32+ x86-64, Windows GUI, base `0x140000000`, EntryPoint `0x1436f9e70`) | `file`, `rabin2 -I`, `rabin2 -e` |
| Engine | **BANG Engine** (*Age of Empires III* line, tree `F:\Agent\p4\stable\Source\{simulation,age3,render,core,...}`) + **RelicLink** online layer (static XSAPI/XAL/libHttpClient), Havok, PopcornFX, AMD FSR 2, Dear ImGui | `rabin2 -I` (PDB `AoMRT_s.pdb`), `strings`, `BANG_Documentation/` folder |

---

## 2. CPU (for static recompilation)

| Field | Value | Evidence |
|---|---|---|
| Architecture and instruction set | x86-64 dominated by **VEX/AVX** (188 725 VEX instructions vs 39 292 legacy SSE in the readable code; 28 569 256-bit `ymm`), indicating `/arch:AVX` or higher. Occasional use of AVX2 (345), FMA3 (~45), AVX-512 (782, OpenSSL dispatch), SSSE3 (528), SSE4.1/4.2 (~69), AES-NI/CLMUL (172), BMI/LZCNT/POPCNT. Exact `/arch` of the encrypted part: **unconfirmed** | Statistical sampling with `objdump -d` over 175 507 readable functions (6.27 M instructions) |
| Tables that help discover the code | `.pdata` intact: **217 816 `RUNTIME_FUNCTION`** (2 613 792 B / 12) covering 92.1 % of `.text` (58.68 MB of 63.8 MB). `.reloc` present (0x7AE00 B), 280 exports | `rabin2 -S`, parsing of the exception directory |
| Hard indirect jumps | Unconfirmed until `.text` is decrypted in memory | `.text` encrypted on disk |
| Runtime-generated code | Not observed (the engine's `.xs` scripts are interpreted/compiled to internal bytecode, no x64 JIT observed) | Structure of `game/ai/`, `game/random_maps/` |
| Executable protection or packing | **No SteamStub** (no `.bind`). However, **~65 % of `.text` is encrypted on disk** (42 309 functions ≥ 64 B, 36.7 MB with 7.8–7.99 bits/byte entropy). EntryPoint (`mainCRTStartup`), CRT, TLS, imports and `.pdata` are in the clear. Microsoft Authenticode signature intact. Protector: **unconfirmed** (0 strings from Denuvo/Themida/VMProtect/Arxan/EAC) | Entropy computed per block and per `.pdata` function, Authenticode verification with `openssl` |
| Threads and shared memory | Heavily multithreaded: `CreateThread`, `_beginthreadex`, **Fibers** (`ConvertThreadToFiber`, `CreateFiber`, `SwitchToFiber`, `DeleteFiber`), SRWLock + ConditionVariable, CriticalSection, Windows Threadpool, Timer Queues, `concrt140.dll` (32 functions), `msvcp140` (`_Thrd/_Mtx/_Cnd`). Will need a memory-ordering (TSO) strategy on x64 | `rabin2 -ij` on `AoMRT_s.exe` |
| Result of the first static test | `.text` is 63.8 MB; ~35 % (19.4 MB, 94 295 functions) is readable on disk and ~65 % (36.7 MB, 42 309 functions) is encrypted (bytes with ~7.9 entropy and 2.05 M `<unknown>` in linear disassembly) | `objdump -d` + entropy script over `.pdata` |
| Chosen path (static / hybrid) and why | **Hybrid x64** (justified per `macky-core/PLAN.md`): ~65 % of `.text` ships encrypted on disk and is decrypted at runtime. Pure static recompilation from disk is not viable; it has to execute/decrypt at startup the first time and cache the translated ARM64 code on disk | Direct entropy evidence in `.text` and Authenticode verification |

---

## 3. Imported DLLs

Total: **1 318 imports** in **109 modules** + **36 delay-imports** in `PartyWin.dll` (**1 354 functions** in **110 modules**, verified with `macky::Pe64Image` and `rabin2 -ij`).

| DLL | From | For | Functions or interfaces used |
|---|---|---|---|
| `kernel32.dll` + `api-ms-win-core-*` (~60 sets) | Windows | Files, threads, **fibers**, virtual memory, synchronization (SRWLock, Threadpool), basic WinRT (`RoInitialize`), registry, COM | ~311 functions (`CreateFile*`, `VirtualAlloc/Protect`, `CreateFiber/SwitchToFiber`, `AcquireSRWLock*`, `CreateThreadpoolWork`, `CreateProcessA`, etc.) |
| `api-ms-win-crt-*` (UCRT), `msvcp140`, `vcruntime140(_1)`, `concrt140` | Windows / MSVC | C/C++ runtime and Concurrency Runtime | 296 UCRT + 214 STL/threads + 27 EH/memcpy + 32 ConcRT |
| `user32.dll`, `gdi32.dll`, `imm32.dll` | Windows | Window, messages, keyboard/mouse input, IME, GDI fonts | 108 `user32` + 32 `gdi32` + 16 `imm32` |
| `d3d12.dll`, `dxgi.dll`, `d3d11.dll`, `d3dcompiler_47.dll` | Windows (DirectX) | 3D rendering (D3D12 main), swapchain/adapters, occasional D3D11/D3DCompile | `D3D12SerializeRootSignature`, `Ordinal_101`, `Ordinal_102`; `CreateDXGIFactory(1)`; `D3D11CreateDevice`; `D3DCompile` |
| `api-ms-win-security-credentials-l1-1-0.dll` | Windows (`advapi32`/`sechost`) | Xbox/XAL credential persistence | **4 functions:** `CredEnumerateW` (with `prefijo*` filter), `CredWriteW`, `CredDeleteW`, `CredFree` (does not use `CredReadW`) |
| `advapi32.dll`, `bcrypt.dll`, `crypt32.dll`, `api-ms-win-security-cryptoapi-*` | Windows | Registry, user/SID, cryptography and certificate store | 8 `advapi32` + 18 `bcrypt` + 12 `crypt32` + 15 CryptoAPI |
| `ws2_32.dll`, `winhttp.dll`, `wininet.dll`, `iphlpapi.dll` | Windows | Sockets, HTTP/TLS and network adapters | 39 `ws2_32` + 17 `winhttp` + 11 `wininet` + 3 `iphlpapi` |
| `shell32.dll`, `ole32.dll`, `oleaut32.dll`, `ntdll.dll`, `winmm.dll`, `version.dll`, `wevtapi.dll`, `shlwapi.dll` | Windows | User paths (`SHGetKnownFolderPath`), COM, x64 unwind (`RtlVirtualUnwind`), timers | 10 `shell32` + 6 OLE + 5 `ntdll` + 2 `winmm` + 3 misc |
| `mfplat.dll`, `mfreadwrite.dll`, `avifil32.dll` | Windows | Media Foundation and AVI writing | 8 `mfplat` (`MFCreateDXGIDeviceManager`) + 2 `mfreadwrite` + 4 `avifil32` |
| `steam_api64.dll` | Third party (Valve, in folder) | Steam license, callbacks, Steam Input, ticket for PlayFab | **12 functions** (exact list in §6) |
| `PlayFabCore.Win32.dll`, `PlayFabServices.Win32.dll`, `PartyWin.dll` (delay-load) | Third party (Microsoft PlayFab, in folder) | Login with Steam ticket, catalog, inventory, CloudScript, networking and voice chat/TTS | 11 `PlayFabCore` + 22 `PlayFabServices` + 36 `PartyWin` |
| `fmod.dll`, `fmodstudio.dll` | Third party (FMOD 2.03.07, in folder) | Full audio engine (decorated C++ API) | 21 `fmod` + 35 `fmodstudio` |
| `bugsplat64.dll`, `gfsdk_aftermath_lib.x64.dll`, `amd_ags_x64.dll` | Third party (in folder) | Crash reporting and GPU diagnostics (stubbable) | 9 `bugsplat` + 9 Aftermath + 2 AMD AGS |

*Note: `WebView2Loader.dll`, `libHttpClient.Win32.dll`, `bink2w64.dll`, `dinput8.dll`, `xinput*.dll` and `GameInput.dll` are **NOT** imported by `AoMRT_s.exe`.*

---

## 4. Graphics

| Field | Value | Evidence |
|---|---|---|
| API | **Direct3D 12** + **DXGI** (main). Includes `d3d12_agility/D3D12Core.dll` v1.602.0.0 (loading mechanism unconfirmed: the exe does not export `D3D12SDKVersion`/`D3D12SDKPath`). It also imports `d3d11.dll!D3D11CreateDevice` and `d3dcompiler_47.dll!D3DCompile` (occasional use to confirm; possibly Media Foundation or ImGui) | `rabin2 -ij`, inspection of exports and `d3d12_agility/` |
| Shader format and version | **100 % DXIL** (zero DXBC SM5): **2 925 SM 6.2** + **39 SM 6.5** (1 500 PS, 1 108 VS, 334 CS, 10 HS, 10 DS, 2 GS). 17 use **Raytracing Tier 1.1** (inline *ray query*: **14 CS** of the AMD FFX denoiser and **3 PS** from PopcornFX), 36 use native 16-bit and 10 WaveOps. Does not import `dxcompiler.dll` | BAR v6 parser (`tools/prepare_shaders.py`, `shaders/manifest.tsv`) |
| Where the shaders are and how many | **2 964 uncompressed `.hlslc` files** inside `game/render/ShaderCacheDX12.bar` (28.3 MB, BAR v6). User cache in `temp/shader_caches/dx12/` | BAR v6 parser on `game/render/ShaderCacheDX12.bar` |
| Resolutions and window modes | Stored in `%USERPROFILE%\Games\Age of Mythology Retold\temp\GraphicalProfile.xml` (UTF-16, `profile version="15"`) + integrated FSR 2 | Inspection of `temp/GraphicalProfile.xml` and `ffxFsr2*` exports |

---

## 5. Audio, input and video

| Field | Value | Evidence |
|---|---|---|
| Audio | **FMOD Studio 2.03.07** (`fmod.dll` + `fmodstudio.dll`, decorated C++ API, 21 `.bank` banks in `game/sound/banks/`). Voice chat/TTS via `PartyWin.dll` | `rabin2 -ij`, `ls game/sound/banks/` |
| Input | Keyboard and mouse via Win32 messages (`user32` + `imm32`). Controller via **Steam Input** (`SteamInput006`, `SteamController008`). No `dinput8`, RawInput or GameInput (`XInput` only in the debug ImGui) | `rabin2 -ij`, `strings` (`input::SteamInputGamepad`) |
| Video | **Bink 2** (`bink2w64.dll` v2.7.11.0 present, `.bk2` videos referenced; dynamic loading to confirm) + **Media Foundation** (`mfplat`/`mfreadwrite`) | `ls`, `rabin2 -ij`, `strings` (`AOE_Microsoft.bk2`) |

---

## 6. Platform and account

| Field | Value | Evidence |
|---|---|---|
| Steam (`steam_api64.dll`) | **Exactly 12 functions:** `SteamInternal_SteamAPI_Init`, `SteamAPI_RestartAppIfNecessary`, `SteamInternal_CreateInterface`, `SteamInternal_FindOrCreateUserInterface`, `SteamInternal_ContextInit`, `SteamAPI_RunCallbacks`, `SteamAPI_RegisterCallback`, `SteamAPI_UnregisterCallback`, `SteamAPI_RegisterCallResult`, `SteamAPI_UnregisterCallResult`, `SteamAPI_GetHSteamUser`, `SteamAPI_Shutdown` | `rabin2 -ij` on `AoMRT_s.exe` |
| Microsoft / Xbox account | **Confirmed: does NOT load `WebView2Loader.dll` in process.** The XAL login flow launches `TestWebClient.exe` / `WebClient.exe` as an external process via `CreateProcessA` (`<url> <targetUrl> <showUrlType>` → prints the target URL or `USER_CANCEL` on `stdout`). Session persistence via `CredEnumerateW` (`prefijo*` filter), `CredWriteW`, `CredDeleteW`, `CredFree`. XSAPI/XAL/libHttpClient linked statically in RelicLink; PlayFab authenticates with a Steam ticket (`PFAuthenticationLoginWithSteamAsync`) | `rabin2 -ij`, `strings` (`Win32XboxPlatform.cpp`), inspection of `TestWebClient.exe.orig` (.NET 4.6.1 WPF + WebView2 1.0.1108.44) and [xbox-login-referencia.md](xbox-login-referencia.md) |
| Anti-cheat or DRM | No SteamStub and no kernel anti-cheat (EAC/BattlEye). Encryption of ~65 % of `.text` on disk (unidentified protector) | `rabin2 -S`, entropy analysis |
| Networking and multiplayer | RelicLink + PlayFab (`PlayFabCore`/`PlayFabServices`/`PartyWin`) + Winsock2 (`ws2_32`), `winhttp`, `wininet`, static OpenSSL | `rabin2 -ij`, `strings` |

---

## 7. Data and paths

| Field | Value | Evidence |
|---|---|---|
| Proprietary file formats | 63 **`.bar` v6** files (~34 GB in `game/`, signature `ESPN`, `alz4` compression), `.xmb` (binary XML), `.ddt` (`RTS4`), `.tmm`/`.tma`/`.data` (models/animations), `.xs` (scripts), `.mythscn`/`.mythsav`/`.mythrec`, `.hlslc`, `.hkt` (Havok), `.pkfx` (PopcornFX), `.bank` (FMOD), `.xaml` (UI) | BAR v6 parser verified on all 63 `.bar` |
| Where it stores saves | `%USERPROFILE%\Games\Age of Mythology Retold\<SteamID64>\savegames\*.mythsav` (on Mac it will map to `~/Documents/Games/Age of Mythology Retold/`) | UTF-16 `strings` of the exe + verification in a CrossOver bottle |
| Where it stores configuration | `<SteamID64>\users\UserProfile.xml`, `LocalKeybindings.xml`, `<SteamID64>\config\user.cfg`, `temp\GraphicalProfile.xml`, `temp\Logs\MythLog.txt`, Registry `Software\Microsoft\Microsoft Games\Age of Mythology Retold` | UTF-16 `strings` + CrossOver bottle (`user.reg`) |

---

## 8. Dependencies and owner (step 4 of *New game*)

| Dependency | Owner | Status |
|---|---|---|
| **x64 (PE32+)** hybrid recompiler / executor with **AVX**, `.pdata`/unwind and **Fibers** support | `macky-core` | Added to PLAN |
| **Direct3D 12 + DXGI → Metal 4** backend (`render_core/frontends/d3d12`) + **DXIL → Metal Shader Converter** pipeline | `macky-core` | Added to PLAN |
| **Steam connector (`steam_api64.dll`)** — 12 functions + Steam Input (decision: lives inside `macky-core`) | `macky-core` | Added to PLAN |
| x64 `win32_shims`: `api-ms-win-core-*`, UCRT/MSVC, `user32`/`gdi32`/`imm32`, `ws2_32`/`winhttp`/`wininet`, `bcrypt`/`crypt32`, `shell32`, `mfplat` | `macky-core` | Added to PLAN |
| `advapi32` / `api-ms-win-security-credentials-l1-1-0`: `CredEnumerateW` (with `prefijo*` filter), `CredWriteW`, `CredDeleteW`, `CredFree` | `macky-core` | Added to PLAN |
| **WKWebView** login bridge (`CreateProcessA` on `TestWebClient.exe` / `WebClient.exe` → `XboxLogin.swift`) | `xbox-bridge` | Updated in PLAN (tested solution in `docs/xbox-login-referencia.md`) |
| BAR v6 extractor for "Preparing shaders" ("Preparando shaders") (`ShaderCacheDX12.bar` → 2 964 `.hlslc`) and `.app` packaging | `aomretold-mac` | Documented in `aomretold-mac/KANBAN.md` |
| Third-party x64 middleware: **FMOD 2.03.07** (wrap the native macOS ARM64 build vs translate), **Bink 2** (`bink2w64.dll`), **PlayFab/Party** (translate x64 vs replace), BugSplat/Aftermath/AGS stubs | Open | Recorded in `aomretold-mac/AGENTS.md` |

---

## 9. Risks

1. **~65 % of `.text` encrypted on disk (42 309 functions):** blocks pure static recompilation and forces an x64 hybrid executor (with translation/decryption at startup and an on-disk cache) and research into which protector decrypts it in memory.
2. **Scale of `macky-core` (x86 32-bit + D3D9 → x64 + AVX + Fibers + D3D12):** `macky-core` today only supports PE32 x86 and D3D9/DDraw. Supporting *AoM Retold* requires opening two large new pillars in `macky-core`: x64 CPU (with AVX and fibers) and a D3D12 frontend on `gpu_metal4`.
3. **17 shaders with Raytracing Tier 1.1 (*ray query*):** they need raytracing support in Metal Shader Converter / Metal 4, or forcing the RT shadows option off by default in `GraphicalProfile.xml`.
4. **Minor items to confirm at runtime:** identity of `d3d12.dll` ordinals 101 and 102, actual use of `D3D11CreateDevice`/`D3DCompile`, loading of `d3d12_agility/D3D12Core.dll` and dynamic loading of `bink2w64.dll`.
