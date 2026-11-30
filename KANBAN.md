# KANBAN — aomretold-mac

## 📋 Ideas / Backlog
- [ ] **Prerrequisito `macky-core` (x64 — fase 2):** expandir `X64HybridExecutor` (UCRT `_initterm_e` / TLS / heap / AVX / `.pdata` unwind / Fibras) hasta alcanzar `WinMain` y el arranque del motor de `AoMRT_s.exe`.
- [ ] **Prerrequisito `macky-core` (Steam — fase 2):** conectar las 12 funciones de `steam_bridge` a la tabla de imports x64 y bombear `RunFrame` de SteamUtils/SteamInput/Controller.
- [ ] **Prerrequisito `macky-core` (D3D12):** frontend `d3d12` + `dxgi` sobre `gpu_metal4` + traductor DXIL → Metal Shader Converter.
- [ ] **Fase 1 (Arranque y Shaders):**
  - [ ] Correr prueba masiva `--convert` de los 2 964 DXIL con Apple Metal Shader Converter (requiere instalar `metal-shaderconverter` desde developer.apple.com).
  - [ ] El juego llega al menú principal en el Mac (decidiendo FMOD ARM64 nativo vs x64 y stubs de BugSplat/Aftermath/AGS).
- [ ] **Fase 2 (Cuenta):**
  - [ ] Integrar `WKWebView` (`xbox-bridge`) interceptando `CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe`, basado en `docs/xbox-login-referencia.md`.
  - [ ] Conectar `win32_cred` (`CredEnumerateW` con filtro `prefijo*`) a los imports x64 de `api-ms-win-security-credentials-l1-1-0.dll` y validar persistencia de sesión Xbox.
- [ ] **Fase 3 (Juego):** partida contra la IA completa, audio FMOD, entrada teclado/ratón/Steam Input y cinemáticas.
- [ ] **Fase 4 (Empaquetado):** `Age of Mythology Retold.app` autónomo y firmado.
- [ ] **Pipeline Xbox PC / Microsoft Store (seguimiento):** vigilar [`xodus-gaming/xodus`](https://github.com/xodus-gaming/xodus) (y `xgameruntime`) desde `xbox-bridge` para soportar también la edición de Xbox PC / Game Pass (paquetes MSIXVC + GDK) además de la de Steam.

---

## 🚧 En Progreso
- [ ] **Syscalls NT directas en `macky-core`:** exportar `Zw*` en el `ntdll.dll` sintético de `X64HybridExecutor` y despachar `syscall` (`0x1438b79cc`, init #15) para atravesar el anti-tamper y llegar a `WinMain` (`0x1401221b0`).

---

## ✅ Hecho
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
