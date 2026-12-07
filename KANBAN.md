# KANBAN — aomretold-mac

## 📋 Ideas / Backlog
- [ ] **Prerrequisito `macky-core` (x64 — fase 2):** expandir `X64HybridExecutor` (UCRT `_initterm_e` / TLS / heap / AVX / `.pdata` unwind / Fibras) hasta alcanzar `WinMain` y el arranque del motor de `AoMRT_s.exe`.
- [ ] **Prerrequisito `macky-core` (Steam — fase 2):** conectar las 12 funciones de `steam_bridge` a la tabla de imports x64 y bombear `RunFrame` de SteamUtils/SteamInput/Controller.
  - **Corrección (estudio de Steam, `macky-core` `fe65693`):** `steam_bridge` le entrega al juego punteros de interfaz arm64 que el código x64 no puede llamar y pasa callbacks sin convertir (pack(4) en Mac vs pack(8) en Windows). Recomendado, como Proton: el `steam_api64.dll` original corre traducido y `macky-core` implementa las 7 exportaciones de `steamclient64.dll`. `SteamAppId` solo va al proceso del juego: si `TestWebClient.exe` lo hereda, el arranque falla con `AppError_16`.
- [x] **Prerrequisito `macky-core` (D3D12), primera rebanada (`62347b2`, sesión de `macky-core`):** puente COM x64 de `d3d12.dll`/`dxgi.dll` (ordinales 101/102, factory hasta 6, swapchain hasta 3, device, colas, fence, command list básica) y MSC integrado: root signature `RTS0` → 1.1 → `IRRootSignatureCreateFromDescriptor` al crear el PSO, con caché de traducción en disco. **Próximo bloqueo esperado:** `CheckFeatureSupport` de `OPTIONS`/`OPTIONS5` (el juego aborta si fallan). Pendiente: prewarm de pipelines y `MTLBinaryArchive` según NX2Apple (lista por usuario, archives pequeños con `.keys`).
- [ ] **Fase 1 (Arranque y Shaders):**
  - [ ] **Root signature global del motor:** el puente de `macky-core` (`bbcc144`) ya guarda cada blob de `CreateRootSignature` en `<shader cache>/rts0/<fnv64>.rts0` (`MACKY_D3D12_RTS0_DIR`; `=0` lo apaga). Falta: primera corrida que llegue a `createDevice` y, en "Preparando el juego", usar esa firma global con `PrepareDxil` para los 2 542 bindless; sin ella se preconvierten solo los 422 sin bindless.
  - [ ] **Anfitrión de AoM (ventana real del Mac):** conectar `macky::X64WindowingOf(ex)->SetHost(HostWindowHooks{…})` (crear ventana → `CAMetalLayer`, move/show/destroy, título, estilo, cursor, portapapeles), `input.Post` para teclado y ratón, y `bridge_cfg.layer_for_hwnd` para DXGI. Helpers en el core (`80a8c4c`): `macky::present::FitWindowToDisplay` (`window_size.hpp`), `FindWindowMetalLayer` (`window_layer.hpp`) y `DirectPresent` (`direct_present.hpp`). Firmas en `macky-core` `include/macky/win32_window.hpp` y `x64_shims_user32_windows.hpp` (`01da661`). Reutilizar el helper de tamaño de ventana y `FindWindowMetalLayer` que `sims2-mac` está pasando al core.
  - [ ] **"Preparando el juego" con `macky::prep`:** cuando exista el launcher de AoM, leer `ShaderCacheDX12.bar` con `macky::formats::Bar`/`ParseDxbc`/`ParseHlslc` y traducir con `PrepareDxil` (guía: `macky-core/docs/preparacion-y-cache.md`); `tools/prepare_shaders.py` queda solo como herramienta de desarrollo.
  - [ ] El juego llega al menú principal en el Mac (decidiendo FMOD ARM64 nativo vs x64 y stubs de BugSplat/Aftermath/AGS).
  - [ ] **Ajuste fino de memoria de video y resolución (cuando el juego corra):** varias pruebas con distintas configuraciones de memoria (`MACKY_DXGI_DEDICATED_MB` y RAM simulada) y resolución para fijar los umbrales reales de texturas Media/Alta, el Budget en vivo y la resolución por defecto; parte de la recomendación provisional de [docs/vram-analisis.md](docs/vram-analisis.md) (§6, §6b y §7). Decisión de Esteban: se ajusta midiendo, no antes.
- [ ] **Fase 2 (Cuenta):**
  - [ ] Integrar `WKWebView` (`xbox-bridge`) interceptando `CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe`, basado en `docs/xbox-login-referencia.md`.
  - [ ] Conectar `win32_cred` (`CredEnumerateW` con filtro `prefijo*`) a los imports x64 de `api-ms-win-security-credentials-l1-1-0.dll` y validar persistencia de sesión Xbox.
- [ ] **Fase 3 (Juego):** partida contra la IA completa, audio FMOD, entrada teclado/ratón/Steam Input y cinemáticas.
- [ ] **Fase 4 (Empaquetado):** `Age of Mythology Retold.app` autónomo y firmado (incluye `libmetalirconverter.dylib` en `Frameworks/`).
- [ ] **Edición Microsoft Store / Game Pass (decidido por Esteban, 2026-12-06):** soportarla además de la de Steam, en el mismo `.app`. Pasos:
  - [ ] Fase 0 de esa edición: conseguir la copia del usuario y llenar su análisis aparte (ejecutable, hash, imports, GDK/`xgameruntime`, DRM). Puede ser otro `.exe` que `AoMRT_s.exe`; no se asume nada.
  - [ ] Descarga y descifrado del paquete MSIXVC con la licencia del usuario (`xodus`), en `xbox-bridge`.
  - [ ] Licencia, propiedad y servicios que pida el juego a `xgameruntime` (tokens XSTS de título, licencia por arranque, add-ons), con login real. Insumo: `../macky-core/docs/metalhorizon-estudio.md`.
  - [ ] Detectar la tienda por la copia (Steam o Store) y elegir el puente; `steam_bridge` solo en la de Steam.

---

## 🚧 En Progreso
- [ ] **`GetAdaptersInfo` (huella de red del anti-tamper):** tarjetas reales del Mac (decisión de Esteban); hoy `AoMRT_s.exe` para ahí a los 388 431 917 pasos (2028/7 109 de `_initterm`).
- [ ] **Hilos invitados, paso 4 (`macky-core`):** `TerminateThread` y APIs de contexto de hilo; `concurrent` en el paso 8.

---

## ✅ Hecho
- [x] **Locales UCRT en `macky-core` (`ddf8ed8`):** `_create_locale` y familia con el locale real del usuario; de 826 a **2028/7 109 inicializadores** (388 431 917 pasos, `ctest` 63/63).
- [x] **Consola de desarrollo global para x64 (`macky-core` `046f461`, sesión de `macky-core`):** FPS, tiempo por cuadro y tirones, memoria de GPU frente al tope reportado, caché de pipelines, excepciones/s, pendientes sin repetir y filtro del log.
- [x] **Topología de CPU en `macky-core` (`09b533e`):** `GetLogicalProcessorInformation[Ex]` con la topología real del Mac; de 28 a **826/7 109 inicializadores** (369 315 560 pasos). El caso de AoM pasa a prueba lenta (`ctest -LE slow` para la vuelta rápida).
- [x] **Huella de red con las tarjetas reales (`macky-core` `46c4343`):** IP Helper x64 con log enmascarado y GUID con sal local; AoM llega a 396 445 088 pasos y para en `ucrt!_wcsupr_s`.
- [x] **Hilos invitados reales, pasos 1–3 (`macky-core` `37b81f5`):** candado `serial`; los 4 hilos secundarios de AoM corren y descifran su código; 388 674 719 pasos totales, 92 `#UD`; ctest 63/63 en las tres variantes, TSan limpio.
- [x] **Estudio de hilos invitados aprobado por Esteban (`macky-core` `5981434`):** hilos reales del Mac con candado `serial` primero y `concurrent` después; el x86 de Sims 2 sigue cooperativo.
- [x] **Registro NT del anti-tamper en `macky-core` (`46d18e9`):** `NtOpenKey`/`NtQueryValueKey`/`NtEnumerateKey`/`NtQueryKey` sobre el registro emulado único, intercambiables con `Reg*` (`ctest` 62/62). AoM todavía no las usa en su camino.
- [x] **Mezclas SSE4.1 sin VEX en `macky-core` (`aa629c7`):** `PBLENDVB`/`BLENDVPS`/`BLENDVPD`; AoM sale del anti-tamper (de 277 831 813 a **369 285 253 pasos**, 28/7 109 de `_initterm`, `ctest` 62/62).
- [x] **Objetos de sincronización NT en `macky-core` (`f3d90b8`):** eventos, semáforos, mutantes y esperas NT sobre la tabla de handles de Win32, `NtCreateThreadEx` (registra sin ejecutar); de 273 179 125 a **277 831 813 pasos** (`ctest` 49/49).
- [x] **Análisis de memoria de video y resolución para AoM ([docs/vram-analisis.md](docs/vram-analisis.md)):** recomendación provisional enviada a `macky-core` (Dedicated = RAM − 8 GiB entre 2 y 16 GiB, Budget dinámico, todo LOCAL en UMA; resolución nativa del panel con la escala de render/FSR 2 del juego). Se ajusta con pruebas cuando el juego corra.
- [x] **Puente D3D12 de `macky-core`, lote 3 (`d257e61`):** heaps, placed, footprints, `CopyTextureRegion`/`CopyResource`, BC1-BC7; quedan los cinco lotes del primer cuadro.
- [x] **Entrega de excepciones x64 en `macky-core` (`2bc014f`):** `KiUserExceptionDispatcher` real, gancho `Wow64PrepareForException`, VEH/SEH/`.pdata`, `NtContinue`; el anti-tamper descifra sus funciones por `#UD` (de 272 915 949 a **273 179 125 pasos**, `ctest` 45/45 en las tres variantes).
- [x] **Puente D3D12 de `macky-core`, lotes 1, 2, 4 y 5 (`f8d0bea`, `8576edb`, `4bcf042`, `b07e1f4`):** `CheckFeatureSupport` completo, DXGI Adapter/Output/SwapChain4, D3DKMT en `gdi32`/`win32u`, compute, `ExecuteIndirect`, fences y timestamps. Riesgo: sin `libmetalirconverter.dylib` en `Frameworks/` el SHADER_MODEL baja a 5.1 y AoM aborta.
- [x] **Aleatoriedad en `macky-core` (`35b003d`):** `RtlGenRandom`, `BCryptGenRandom`, `CryptGenRandom`, `ProcessPrng`, `rand_s` (real por defecto, semilla en pruebas) y arreglo de `VirtualAlloc(NULL)` (de 13 092 908 a **272 915 949 pasos**, `ctest` 24/24).
- [x] **Prueba masiva de shaders con Metal Shader Converter 4.0.3:** `prepare_shaders.py` apunta a macOS 15 y agrupa causas; **422/2 964** convierten y los 2 542 restantes fallan solo por falta de root signature (no viene embebida en los `.hlslc`).
- [x] **Familia `SYSTEMTIME`/`FILETIME` y zona horaria en `macky-core` (`c74f5ba`):** reloj único anclado a la hora real del host; el chequeo de reloj del anti-tamper contra `athens.dat` pasa (de 12 019 855 a **13 092 908 pasos**, `ctest` 23/23).
- [x] **E/S de archivos NT en `macky-core` (`1e71383`):** traducción de rutas única (`GuestPathMap`) para Win32 y NT, `RtlDosPathNameToNtPathName_U`, `NtCreateFile`/`NtOpenFile`/`NtReadFile`/`NtQueryInformationFile` y secciones sobre archivo, solo lectura (de 11 510 806 a **12 019 855 pasos**, `ctest` 22/22).
- [x] **Familia `printf` UCRT en `macky-core` (`a3f0ec4`):** formateador único angosto/ancho y 14 puntos de entrada `__stdio_common_v*printf*` con ~260 casos de prueba (de 10 382 904 a **11 510 806 pasos**, `ctest` 22/22).
- [x] **Syscalls NT directas en `macky-core` (`de728e9`):** `Nt*`/`Zw*` con stubs reales en el `ntdll` sintético, despacho de `syscall` y 52 servicios; el anti-tamper del init #15 pasa (de 7 627 647 a **10 382 904 pasos**, `ctest` 21/21 en verde).
- [x] Carpeta, plan y archivos de agentes.
- [x] El reemplazo de WebView2 vive en `xbox-bridge`.
- [x] Repositorio Git local inicializado (`main`, commits locales).
- [x] Recuperada y documentada la solución previa de `WKWebView` (`XboxLogin.swift`) y `CredEnumerateW` en `docs/xbox-login-referencia.md`.
- [x] **Fase 0: análisis del ejecutable original** completado en `docs/analisis.md` (con evidencia de `AoMRT_s.exe`, 2 964 shaders DXIL, `TestWebClient.exe.orig`, 12 imports de `steam_api64.dll` y brecha con `macky-core`).
- [x] Dependencias de la Fase 0 registradas en `macky-core/PLAN.md` y `xbox-bridge/PLAN.md`.
- [x] **Conector `steam_bridge` en `macky-core`:** implementado en ARM64 nativo sobre `steamclient.dylib` universal de Valve, contrastado contra el desensamblado de `steam_api64.dll` original (`SteamClient021` + `SteamUtils010` + `SteamUser023`, 14 pruebas unitarias) y **validado en vivo** contra Steam abierto (`app=1934680`, `logged_on=1`, `owns=1`).
- [x] **Cargador PE32+ x64 (`macky::Pe64Image`) en `macky-core`:** secciones, imports 64-bit, delay-imports, exports, `.pdata` (`RUNTIME_FUNCTION`) y TLS; validado contra PE sintético y contra `AoMRT_s.exe` real (`ctest` en verde).
- [x] **Shims `win32_cred` (`advapi32` `Cred*`) en `macky-core`:** `CredWriteW`, `CredReadW`, `CredEnumerateW` (filtro `prefijo*` sin distinguir mayúsculas + `ERROR_NOT_FOUND`), `CredDeleteW`, `CredFree` y guardado atómico `0600` con `.bak` (`ctest` en verde).
- [x] **`X64HybridExecutor` + `x64_shims_crt` (AVX + ~200 shims UCRT/kernel32) en `macky-core`:** ejecutó **7 627 647 pasos reales de `AoMRT_s.exe`** (608 imports, 2/2 `_initterm_e`, 14/7 109 `_initterm`, lee `game.cfg`/`data.bar`/`render.bar`) hasta la syscall directa del anti-tamper en `0x1438b79cc` (`ctest` 4/4 en verde).
- [x] **Extractor BAR v6 y manifiesto DXIL (`aomretold-mac`):** `tools/prepare_shaders.py`, `shaders/manifest.tsv` (2 964 shaders deterministas) y `tests/test_prepare_shaders.py` (14/14 en verde).
