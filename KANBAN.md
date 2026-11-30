# KANBAN — aomretold-mac

## 📋 Ideas / Backlog
- [ ] **Prerrequisito `macky-core` (x64):** cargador PE32+ x64, ejecutor híbrido x64 (AVX + `.pdata`/unwind + Fibras) y shims Win32 x64 (`api-ms-win-core-*`, UCRT/MSVC, `advapi32` `Cred*` con filtro `prefijo*`).
- [ ] **Prerrequisito `macky-core` (Steam):** módulo conector `steam_api64.dll` (12 funciones + Steam Input) dentro de `macky-core` contra el cliente Steam de macOS.
- [ ] **Prerrequisito `macky-core` (D3D12):** frontend `d3d12` + `dxgi` sobre `gpu_metal4` + traductor DXIL → Metal Shader Converter.
- [ ] **Fase 1 (Arranque y Shaders):**
  - [ ] Extractor BAR v6 para `game/render/ShaderCacheDX12.bar` (2 964 `.hlslc` DXIL) + prueba de conversión con Metal Shader Converter.
  - [ ] El juego llega al menú principal en el Mac (decidiendo FMOD ARM64 nativo vs x64 y stubs de BugSplat/Aftermath/AGS).
- [ ] **Fase 2 (Cuenta):**
  - [ ] Integrar conector Steam de `macky-core` (`steam_api64.dll` + ticket para PlayFab).
  - [ ] Integrar `WKWebView` (`xbox-bridge`) interceptando `CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe`, basado en `docs/xbox-login-referencia.md`.
  - [ ] Validar persistencia de sesión Xbox con `CredEnumerateW` (`prefijo*`).
- [ ] **Fase 3 (Juego):** partida contra la IA completa, audio FMOD, entrada teclado/ratón/Steam Input y cinemáticas.
- [ ] **Fase 4 (Empaquetado):** `Age of Mythology Retold.app` autónomo y firmado.

---

## 🚧 En Progreso
- [ ] Definir primer hito ejecutable en `macky-core` (¿arrancar por conector `steam_api64` + prueba de conversión DXIL en `ShaderCacheDX12.bar`, o por cargador PE32+ x64?).

---

## ✅ Hecho
- [x] Carpeta, plan y archivos de agentes.
- [x] El reemplazo de WebView2 vive en `xbox-bridge`.
- [x] Repositorio Git local inicializado (`main`, commits locales).
- [x] Recuperada y documentada la solución previa de `WKWebView` (`XboxLogin.swift`) y `CredEnumerateW` en `docs/xbox-login-referencia.md`.
- [x] **Fase 0: análisis del ejecutable original** completado en `docs/analisis.md` (con evidencia de `AoMRT_s.exe`, 2 964 shaders DXIL, `TestWebClient.exe.orig`, 12 imports de `steam_api64.dll` y brecha con `macky-core`).
- [x] Dependencias de la Fase 0 registradas en `macky-core/PLAN.md` y `xbox-bridge/PLAN.md`.
