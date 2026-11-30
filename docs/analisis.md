# Análisis del original: Age of Mythology: Retold (aomretold-mac)

Análisis de solo lectura sobre la copia de Steam del usuario en `/Volumes/Teban SD/SteamLibrary/steamapps/common/Age of Mythology Retold` (AppID `1934680`, manifest `appmanifest_1934680.acf`). No se modificó ningún archivo del juego.

> **Nota sobre archivos modificados por una sesión previa en la carpeta del juego:** `BugSplat64.dll` (19 KB, 25-nov-2026), `TestWebClient.exe` (15.8 KB, 23-nov-2026), `XboxLogin` (arm64) y `WebView2Loader.dll` (x86 en raíz) pertenecen al parche previo de CrossOver; los originales están en `BugSplat64_orig.dll` y `TestWebClient.exe.orig`. `AoMRT_s.exe` está 100 % íntegro (Authenticode SHA-256 verificado contra firma de Microsoft Corporation).

---

## 1. Identidad

| Campo | Valor | Evidencia |
|---|---|---|
| Juego y edición | *Age of Mythology: Retold* (Steam) | `appmanifest_1934680.acf` |
| Tienda y versión | Steam AppID `1934680`, buildid `23996698`, depot `1934681`, versión `100.19.17020.0`, compilado `2026-07-01 04:48:23 UTC` (~36.6 GB) | `appmanifest_1934680.acf`, cabecera COFF y `VS_FIXEDFILEINFO` |
| Ejecutable(s) principal(es) | `AoMRT_s.exe` (91 081 056 B, ~87 MB). Auxiliares: `BattleServer.exe` (3.8 MB), `TestWebClient.exe.orig` (.NET), `AOEURLHelper.exe`, `AoEURLInstaller_Steam.exe`, `BsSndRpt64.exe` | `ls -la`, `rabin2 -I` |
| Arquitectura (x86 / x64) | **x64** (PE32+ x86-64, Windows GUI, base `0x140000000`, EntryPoint `0x1436f9e70`) | `file`, `rabin2 -I`, `rabin2 -e` |
| Motor | **BANG Engine** (línea *Age of Empires III*, árbol `F:\Agent\p4\stable\Source\{simulation,age3,render,core,...}`) + capa en línea **RelicLink** (XSAPI/XAL/libHttpClient estáticos), Havok, PopcornFX, AMD FSR 2, Dear ImGui | `rabin2 -I` (PDB `AoMRT_s.pdb`), `strings`, carpeta `BANG_Documentation/` |

---

## 2. CPU (para la recompilación estática)

| Campo | Valor | Evidencia |
|---|---|---|
| Arquitectura y conjunto de instrucciones | x86-64 con predominio de **VEX/AVX** (188 725 instrucciones VEX vs 39 292 SSE heredado en el código legible; 28 569 `ymm` 256-bit), indicando compilación `/arch:AVX` o superior. Uso puntual de AVX2 (345), FMA3 (~45), AVX-512 (782, despacho OpenSSL), SSSE3 (528), SSE4.1/4.2 (~69), AES-NI/CLMUL (172), BMI/LZCNT/POPCNT. `/arch` exacto de la parte cifrada: **sin confirmar** | Muestreo estadístico con `objdump -d` sobre 175 507 funciones legibles (6.27 M instrucciones) |
| Tablas que ayudan a descubrir el código | `.pdata` intacta: **217 816 `RUNTIME_FUNCTION`** (2 613 792 B / 12) que cubren el 92.1 % de `.text` (58.68 MB de 63.8 MB). `.reloc` presente (0x7AE00 B), 280 exports | `rabin2 -S`, parseo del directorio de excepciones |
| Saltos indirectos difíciles | Sin confirmar hasta descifrar `.text` en memoria | `.text` cifrado en disco |
| Código generado en ejecución | No observado (scripts `.xs` del motor son interpretados/compilados a bytecode interno, no JIT x64 observado) | Estructura de `game/ai/`, `game/random_maps/` |
| Protección o empaquetado del ejecutable | **Sin SteamStub** (no hay `.bind`). Sin embargo, **~65 % de `.text` está cifrado en disco** (42 309 funciones ≥ 64 B, 36.7 MB con entropía 7.8–7.99 bits/byte). EntryPoint (`mainCRTStartup`), CRT, TLS, imports y `.pdata` están en claro. Firma Authenticode de Microsoft íntegra. Protector: **sin confirmar** (0 cadenas de Denuvo/Themida/VMProtect/Arxan/EAC) | Cálculo de entropía por bloque y por función `.pdata`, verificación Authenticode con `openssl` |
| Hilos y memoria compartida | Fuertemente multihilo: `CreateThread`, `_beginthreadex`, **Fibras** (`ConvertThreadToFiber`, `CreateFiber`, `SwitchToFiber`, `DeleteFiber`), SRWLock + ConditionVariable, CriticalSection, Threadpool de Windows, Timer Queues, `concrt140.dll` (32 funciones), `msvcp140` (`_Thrd/_Mtx/_Cnd`). Requerirá estrategia de orden de memoria (TSO) en x64 | `rabin2 -ij` sobre `AoMRT_s.exe` |
| Resultado de la primera prueba estática | `.text` tiene 63.8 MB; ~35 % (19.4 MB, 94 295 funciones) es legible en disco y ~65 % (36.7 MB, 42 309 funciones) está cifrado (bytes con entropía ~7.9 y 2.05 M `<unknown>` en desensamblado lineal) | `objdump -d` + script de entropía por `.pdata` |
| Vía elegida (estática / híbrida) y por qué | **Híbrida x64** (justificada según `macky-core/PLAN.md`): ~65 % de `.text` viene cifrado de fábrica en disco y se descifra en tiempo de ejecución. La recompilación estática pura desde disco es inviable; se requiere ejecutar/descifrar en arranque la primera vez y cachear en disco el código ARM64 traducido | Evidencia directa de entropía en `.text` y verificación Authenticode |

---

## 3. DLLs que importa

Total: **1 318 imports** en **109 módulos** + **36 delay-imports** en `PartyWin.dll` (**1 354 funciones** en **110 módulos**, verificado con `macky::Pe64Image` y `rabin2 -ij`).

| DLL | De quién | Para qué | Funciones o interfaces que usa |
|---|---|---|---|
| `kernel32.dll` + `api-ms-win-core-*` (~60 sets) | Windows | Archivos, hilos, **fibras**, memoria virtual, sincronización (SRWLock, Threadpool), WinRT básico (`RoInitialize`), registro, COM | ~311 funciones (`CreateFile*`, `VirtualAlloc/Protect`, `CreateFiber/SwitchToFiber`, `AcquireSRWLock*`, `CreateThreadpoolWork`, `CreateProcessA`, etc.) |
| `api-ms-win-crt-*` (UCRT), `msvcp140`, `vcruntime140(_1)`, `concrt140` | Windows / MSVC | Runtime C/C++ y Concurrency Runtime | 296 UCRT + 214 STL/threads + 27 EH/memcpy + 32 ConcRT |
| `user32.dll`, `gdi32.dll`, `imm32.dll` | Windows | Ventana, mensajes, entrada teclado/ratón, IME, fuentes GDI | 108 `user32` + 32 `gdi32` + 16 `imm32` |
| `d3d12.dll`, `dxgi.dll`, `d3d11.dll`, `d3dcompiler_47.dll` | Windows (DirectX) | Renderizado 3D (D3D12 principal), swapchain/adaptadores, D3D11/D3DCompile puntual | `D3D12SerializeRootSignature`, `Ordinal_101`, `Ordinal_102`; `CreateDXGIFactory(1)`; `D3D11CreateDevice`; `D3DCompile` |
| `api-ms-win-security-credentials-l1-1-0.dll` | Windows (`advapi32`/`sechost`) | Persistencia de credenciales Xbox/XAL | **4 funciones:** `CredEnumerateW` (con filtro `prefijo*`), `CredWriteW`, `CredDeleteW`, `CredFree` (no usa `CredReadW`) |
| `advapi32.dll`, `bcrypt.dll`, `crypt32.dll`, `api-ms-win-security-cryptoapi-*` | Windows | Registro, usuario/SID, criptografía y almacén de certificados | 8 `advapi32` + 18 `bcrypt` + 12 `crypt32` + 15 CryptoAPI |
| `ws2_32.dll`, `winhttp.dll`, `wininet.dll`, `iphlpapi.dll` | Windows | Sockets, HTTP/TLS y adaptadores de red | 39 `ws2_32` + 17 `winhttp` + 11 `wininet` + 3 `iphlpapi` |
| `shell32.dll`, `ole32.dll`, `oleaut32.dll`, `ntdll.dll`, `winmm.dll`, `version.dll`, `wevtapi.dll`, `shlwapi.dll` | Windows | Rutas de usuario (`SHGetKnownFolderPath`), COM, unwind x64 (`RtlVirtualUnwind`), timers | 10 `shell32` + 6 OLE + 5 `ntdll` + 2 `winmm` + 3 misc |
| `mfplat.dll`, `mfreadwrite.dll`, `avifil32.dll` | Windows | Media Foundation y escritura AVI | 8 `mfplat` (`MFCreateDXGIDeviceManager`) + 2 `mfreadwrite` + 4 `avifil32` |
| `steam_api64.dll` | Terceros (Valve, en carpeta) | Licencia Steam, callbacks, Steam Input, ticket para PlayFab | **12 funciones** (lista exacta en §6) |
| `PlayFabCore.Win32.dll`, `PlayFabServices.Win32.dll`, `PartyWin.dll` (delay-load) | Terceros (Microsoft PlayFab, en carpeta) | Login con ticket Steam, catálogo, inventario, CloudScript, red y chat de voz/TTS | 11 `PlayFabCore` + 22 `PlayFabServices` + 36 `PartyWin` |
| `fmod.dll`, `fmodstudio.dll` | Terceros (FMOD 2.03.07, en carpeta) | Motor de audio completo (API C++ decorada) | 21 `fmod` + 35 `fmodstudio` |
| `bugsplat64.dll`, `gfsdk_aftermath_lib.x64.dll`, `amd_ags_x64.dll` | Terceros (en carpeta) | Reporte de crashes y diagnóstico GPU (stubbeables) | 9 `bugsplat` + 9 Aftermath + 2 AMD AGS |

*Nota: `WebView2Loader.dll`, `libHttpClient.Win32.dll`, `bink2w64.dll`, `dinput8.dll`, `xinput*.dll` y `GameInput.dll` **NO** son importadas por `AoMRT_s.exe`.*

---

## 4. Gráficos

| Campo | Valor | Evidencia |
|---|---|---|
| API | **Direct3D 12** + **DXGI** (principal). Incluye `d3d12_agility/D3D12Core.dll` v1.602.0.0 (mecanismo de carga sin confirmar: el exe no exporta `D3D12SDKVersion`/`D3D12SDKPath`). También importa `d3d11.dll!D3D11CreateDevice` y `d3dcompiler_47.dll!D3DCompile` (uso puntual por confirmar; posiblemente Media Foundation o ImGui) | `rabin2 -ij`, inspección de exports y `d3d12_agility/` |
| Formato y versión de shaders | **100 % DXIL** (cero DXBC SM5): **2 925 SM 6.2** + **39 SM 6.5** (1 500 PS, 1 108 VS, 334 CS, 10 HS, 10 DS, 2 GS). 17 usan **Raytracing Tier 1.1** (*ray query* inline: **14 CS** del denoiser AMD FFX y **3 PS** de PopcornFX), 36 usan 16-bit nativo y 10 WaveOps. No importa `dxcompiler.dll` | Parser BAR v6 (`tools/prepare_shaders.py`, `shaders/manifest.tsv`) |
| Dónde están los shaders y cuántos son | **2 964 archivos `.hlslc`** sin comprimir dentro de `game/render/ShaderCacheDX12.bar` (28.3 MB, BAR v6). Caché de usuario en `temp/shader_caches/dx12/` | Parser BAR v6 sobre `game/render/ShaderCacheDX12.bar` |
| Resoluciones y modos de ventana | Guardados en `%USERPROFILE%\Games\Age of Mythology Retold\temp\GraphicalProfile.xml` (UTF-16, `profile version="15"`) + FSR 2 integrado | Inspección de `temp/GraphicalProfile.xml` y exports `ffxFsr2*` |

---

## 5. Audio, entrada y video

| Campo | Valor | Evidencia |
|---|---|---|
| Audio | **FMOD Studio 2.03.07** (`fmod.dll` + `fmodstudio.dll`, API C++ decorada, 21 bancos `.bank` en `game/sound/banks/`). Chat de voz/TTS vía `PartyWin.dll` | `rabin2 -ij`, `ls game/sound/banks/` |
| Entrada | Teclado y ratón vía mensajes Win32 (`user32` + `imm32`). Mando vía **Steam Input** (`SteamInput006`, `SteamController008`). Sin `dinput8`, RawInput ni GameInput (`XInput` solo en ImGui de debug) | `rabin2 -ij`, `strings` (`input::SteamInputGamepad`) |
| Video | **Bink 2** (`bink2w64.dll` v2.7.11.0 presente, videos `.bk2` referenciados; carga dinámica por confirmar) + **Media Foundation** (`mfplat`/`mfreadwrite`) | `ls`, `rabin2 -ij`, `strings` (`AOE_Microsoft.bk2`) |

---

## 6. Plataforma y cuenta

| Campo | Valor | Evidencia |
|---|---|---|
| Steam (`steam_api64.dll`) | **12 funciones exactas:** `SteamInternal_SteamAPI_Init`, `SteamAPI_RestartAppIfNecessary`, `SteamInternal_CreateInterface`, `SteamInternal_FindOrCreateUserInterface`, `SteamInternal_ContextInit`, `SteamAPI_RunCallbacks`, `SteamAPI_RegisterCallback`, `SteamAPI_UnregisterCallback`, `SteamAPI_RegisterCallResult`, `SteamAPI_UnregisterCallResult`, `SteamAPI_GetHSteamUser`, `SteamAPI_Shutdown` | `rabin2 -ij` sobre `AoMRT_s.exe` |
| Cuenta de Microsoft / Xbox | **Confirmado: NO carga `WebView2Loader.dll` en proceso.** El flujo de login de XAL lanza `TestWebClient.exe` / `WebClient.exe` como proceso externo vía `CreateProcessA` (`<url> <targetUrl> <showUrlType>` → imprime URL destino o `USER_CANCEL` en `stdout`). Persistencia de sesión vía `CredEnumerateW` (filtro `prefijo*`), `CredWriteW`, `CredDeleteW`, `CredFree`. XSAPI/XAL/libHttpClient enlazados estáticamente en RelicLink; PlayFab autentica con ticket de Steam (`PFAuthenticationLoginWithSteamAsync`) | `rabin2 -ij`, `strings` (`Win32XboxPlatform.cpp`), inspección de `TestWebClient.exe.orig` (.NET 4.6.1 WPF + WebView2 1.0.1108.44) y [xbox-login-referencia.md](xbox-login-referencia.md) |
| Antitrampas o DRM | Sin SteamStub y sin antitrampas kernel (EAC/BattlEye). Cifrado de ~65 % de `.text` en disco (protector no identificado) | `rabin2 -S`, análisis de entropía |
| Red y multijugador | RelicLink + PlayFab (`PlayFabCore`/`PlayFabServices`/`PartyWin`) + Winsock2 (`ws2_32`), `winhttp`, `wininet`, OpenSSL estático | `rabin2 -ij`, `strings` |

---

## 7. Datos y rutas

| Campo | Valor | Evidencia |
|---|---|---|
| Formatos de archivo propios | 63 archivos **`.bar` v6** (~34 GB en `game/`, firma `ESPN`, compresión `alz4`), `.xmb` (XML binario), `.ddt` (`RTS4`), `.tmm`/`.tma`/`.data` (modelos/animaciones), `.xs` (scripts), `.mythscn`/`.mythsav`/`.mythrec`, `.hlslc`, `.hkt` (Havok), `.pkfx` (PopcornFX), `.bank` (FMOD), `.xaml` (UI) | Parser BAR v6 verificado sobre los 63 `.bar` |
| Dónde guarda partidas | `%USERPROFILE%\Games\Age of Mythology Retold\<SteamID64>\savegames\*.mythsav` (en Mac mapeará a `~/Documents/Games/Age of Mythology Retold/`) | `strings` UTF-16 del exe + verificación en botella CrossOver |
| Dónde guarda configuración | `<SteamID64>\users\UserProfile.xml`, `LocalKeybindings.xml`, `<SteamID64>\config\user.cfg`, `temp\GraphicalProfile.xml`, `temp\Logs\MythLog.txt`, Registro `Software\Microsoft\Microsoft Games\Age of Mythology Retold` | `strings` UTF-16 + botella CrossOver (`user.reg`) |

---

## 8. Dependencias y dueño (paso 4 de *Juego nuevo*)

| Dependencia | Dueño | Estado |
|---|---|---|
| Recompilador / ejecutor híbrido **x64 (PE32+)** con soporte **AVX**, `.pdata`/unwind y **Fibras** | `macky-core` | Agregado al PLAN |
| Backend **Direct3D 12 + DXGI → Metal 4** (`render_core/frontends/d3d12`) + pipeline **DXIL → Metal Shader Converter** | `macky-core` | Agregado al PLAN |
| Conector **Steam (`steam_api64.dll`)** — 12 funciones + Steam Input (decisión: vive dentro de `macky-core`) | `macky-core` | Agregado al PLAN |
| `win32_shims` x64: `api-ms-win-core-*`, UCRT/MSVC, `user32`/`gdi32`/`imm32`, `ws2_32`/`winhttp`/`wininet`, `bcrypt`/`crypt32`, `shell32`, `mfplat` | `macky-core` | Agregado al PLAN |
| `advapi32` / `api-ms-win-security-credentials-l1-1-0`: `CredEnumerateW` (con filtro `prefijo*`), `CredWriteW`, `CredDeleteW`, `CredFree` | `macky-core` | Agregado al PLAN |
| Puente de login **WKWebView** (`CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe` → `XboxLogin.swift`) | `xbox-bridge` | Actualizado en PLAN (solución probada en `docs/xbox-login-referencia.md`) |
| Extractor BAR v6 para "Preparando shaders" (`ShaderCacheDX12.bar` → 2 964 `.hlslc`) y empaquetado `.app` | `aomretold-mac` | Documentado en `aomretold-mac/KANBAN.md` |
| Middleware x64 de terceros: **FMOD 2.03.07** (envolver a build ARM64 nativa de macOS vs traducir), **Bink 2** (`bink2w64.dll`), **PlayFab/Party** (traducir x64 vs reemplazar), stubs de BugSplat/Aftermath/AGS | Abierto | Registrado en `aomretold-mac/AGENTS.md` |

---

## 9. Riesgos

1. **~65 % de `.text` cifrado en disco (42 309 funciones):** bloquea la recompilación estática pura y obliga a un ejecutor híbrido x64 (con traducción/descifrado en arranque y caché en disco) y a investigar qué protector lo descifra en memoria.
2. **Escala de `macky-core` (x86 32-bit + D3D9 → x64 + AVX + Fibras + D3D12):** `macky-core` hoy solo soporta PE32 x86 y D3D9/DDraw. Soportar *AoM Retold* exige abrir dos pilares nuevos grandes en `macky-core`: CPU x64 (con AVX y fibras) y frontend D3D12 sobre `gpu_metal4`.
3. **17 shaders con Raytracing Tier 1.1 (*ray query*):** requieren soporte de raytracing en Metal Shader Converter / Metal 4 o forzar la opción de sombras RT desactivada por defecto en `GraphicalProfile.xml`.
4. **Pendientes menores por confirmar en ejecución:** identidad de `d3d12.dll` ordinales 101 y 102, uso real de `D3D11CreateDevice`/`D3DCompile`, carga de `d3d12_agility/D3D12Core.dll` y carga dinámica de `bink2w64.dll`.
