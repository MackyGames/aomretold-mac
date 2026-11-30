# KANBAN — aomretold-mac

## 📋 Ideas / Backlog
- [ ] **Fase 1:** el juego llega al menú principal en el Mac.
- [ ] **Fase 2 (Cuenta):**
  - [ ] Conector de Steam en `macky-core` (`steam_api64.dll` → validación legítima con cliente Steam de macOS).
  - [ ] Integrar `WKWebView` (`xbox-bridge`) interceptando `WebClient.exe` / `TestWebClient.exe` (y `WebView2Loader.dll` si aplica), basado en `docs/xbox-login-referencia.md`.
  - [ ] Persistencia de credenciales Xbox en `macky-core` (`advapi32`: `CredEnumerateW` con filtro `prefijo*`, `CredReadW`, `CredWriteW`, `CredDeleteW`, `CredFree`).
- [ ] **Fase 3:** partida contra la IA completa.
- [ ] **Fase 4:** `.app` autónomo y firmado.
- [ ] Registrar cada dependencia del análisis en el `PLAN.md` de su módulo (`macky-core`, `xbox-bridge`).

---

## 🚧 En Progreso
- [ ] **Fase 0: análisis del ejecutable original** (`docs/analisis.md`): DLLs, API gráfica, WebView2/`WebClient.exe`, servicios de Xbox, Steam, rutas de datos. *(Bloqueado hasta montar `/Volumes/Teban SD`)*

---

## ✅ Hecho
- [x] Carpeta, plan y archivos de agentes.
- [x] El reemplazo de WebView2 vive en `xbox-bridge`.
- [x] Repositorio Git local inicializado (`main`, commits locales).
- [x] Recuperada y documentada la solución previa de `WKWebView` (`XboxLogin.swift`) y `CredEnumerateW` en `docs/xbox-login-referencia.md`.
