# KANBAN — aomretold-mac

## 📋 Ideas / Backlog
- [ ] **Prerrequisito `macky-core` (x64):** cargador PE32+ x64, ejecutor híbrido x64 (AVX + `.pdata`/unwind + Fibras) y shims Win32 x64 (`api-ms-win-core-*`, UCRT/MSVC, `advapi32` `Cred*` con filtro `prefijo*`).
- [ ] **Prerrequisito `macky-core` (Steam — fase 2):** contrastar índices de vtable de `steam_bridge` contra `steam_api64.dll` original y conectar las 12 funciones a la tabla de imports x64.
- [ ] **Prerrequisito `macky-core` (D3D12):** frontend `d3d12` + `dxgi` sobre `gpu_metal4` + traductor DXIL → Metal Shader Converter.
- [ ] **Fase 1 (Arranque y Shaders):**
  - [ ] Correr prueba masiva `--convert` de los 2 964 DXIL con Apple Metal Shader Converter (requiere instalar `metal-shaderconverter` desde developer.apple.com).
  - [ ] El juego llega al menú principal en el Mac (decidiendo FMOD ARM64 nativo vs x64 y stubs de BugSplat/Aftermath/AGS).
- [ ] **Fase 2 (Cuenta):**
  - [ ] Probar `steam_bridge` en vivo contra Steam abierto (`MACKY_STEAM_LIVE=1`, AppID `1934680`).
  - [ ] Integrar `WKWebView` (`xbox-bridge`) interceptando `CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe`, basado en `docs/xbox-login-referencia.md`.
  - [ ] Validar persistencia de sesión Xbox con `CredEnumerateW` (`prefijo*`).
- [ ] **Fase 3 (Juego):** partida contra la IA completa, audio FMOD, entrada teclado/ratón/Steam Input y cinemáticas.
- [ ] **Fase 4 (Empaquetado):** `Age of Mythology Retold.app` autónomo y firmado.
- [ ] **Pipeline Xbox PC / Microsoft Store (seguimiento):** vigilar [`xodus-gaming/xodus`](https://github.com/xodus-gaming/xodus) (y `xgameruntime`) desde `xbox-bridge` para soportar también la edición de Xbox PC / Game Pass (paquetes MSIXVC + GDK) además de la de Steam.

---

## 🚧 En Progreso
- [ ] Probar `steam_bridge` en vivo con Steam abierto (AppID `1934680`) e iniciar cargador PE32+ x64 en `macky-core`.

---

## ✅ Hecho
- [x] Carpeta, plan y archivos de agentes.
- [x] El reemplazo de WebView2 vive en `xbox-bridge`.
- [x] Repositorio Git local inicializado (`main`, commits locales).
- [x] Recuperada y documentada la solución previa de `WKWebView` (`XboxLogin.swift`) y `CredEnumerateW` en `docs/xbox-login-referencia.md`.
- [x] **Fase 0: análisis del ejecutable original** completado en `docs/analisis.md` (con evidencia de `AoMRT_s.exe`, 2 964 shaders DXIL, `TestWebClient.exe.orig`, 12 imports de `steam_api64.dll` y brecha con `macky-core`).
- [x] Dependencias de la Fase 0 registradas en `macky-core/PLAN.md` y `xbox-bridge/PLAN.md`.
- [x] **Conector `steam_bridge` en `macky-core`:** implementado en ARM64 nativo sobre `steamclient.dylib` universal de Valve (`12` funciones de `steam_api64.dll`), `ctest` 17/17 en verde.
- [x] **Extractor BAR v6 y manifiesto DXIL (`aomretold-mac`):** `tools/prepare_shaders.py`, `shaders/manifest.tsv` (2 964 shaders deterministas) y `tests/test_prepare_shaders.py` (14/14 en verde).
