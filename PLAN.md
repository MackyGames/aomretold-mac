# aomretold-mac — Plan de Arquitectura

Port nativo para macOS en Apple Silicon (ARM64) de *Age of Mythology: Retold*, versiones de Steam y de Microsoft Store / Game Pass, a partir de la copia del usuario.

---

## 🎯 Objetivo
Entregar un `Age of Mythology Retold.app` que arranque con la cuenta de Steam del usuario, inicie sesión con su cuenta de Microsoft como lo hace el original y se juegue igual que en Windows.

---

## 🧱 Dependencias del ecosistema
* **`steam-bridge`:** validar la propiedad del juego con el cliente de Steam para macOS (edición de Steam).
* **Edición Microsoft Store / Game Pass (decidido 2026-12-06):** `xbox-bridge` descarga y descifra el paquete MSIXVC con la licencia del usuario y cubre `xgameruntime`; su ejecutable se analiza aparte.
* **`xbox-bridge`:** el original usa Edge WebView2 para la ventana de login de Microsoft. `xbox-bridge` lo reemplaza con una vista web de macOS, y también cubre los servicios de Xbox que use el juego.
* **`macky-core` (formatos):** el runtime lee `ShaderCacheDX12.bar` y los `.hlslc` con `macky::formats::Bar`, `ParseHlslc` y `ParseDxbc` (`macky-core/include/macky/formats/`), porque el juego no puede llevar Python. `tools/prepare_shaders.py` queda como herramienta de desarrollo y referencia del formato (manifiesto, extracción, conversión con Metal Shader Converter); la CLI `macky_formatos` (`bar list`, `bar extract`, `dxbc info`) sirve para comparar a mano.
* **`macky-core`:** solo si el juego termina pasando por la capa Win32 / DirectX. Por confirmar después del análisis.

---

## 🚀 Plan de Implementación

* **Fase 0 (Análisis del original):** antes de escribir código, llenar `docs/analisis.md` desde `../macky-core/docs/plantilla-analisis.md`, con evidencia. Al terminar, cada dependencia queda registrada en el `PLAN.md` del módulo dueño. Lo primero que hay que averiguar:
  * Ejecutable(s), arquitectura, DLLs que importa y API gráfica (DirectX 11 / 12, por verificar).
  * Cuánto del código descubre la recompilación estática, si tiene protección o código generado en ejecución, y cuántos hilos comparten memoria. Decide si basta con estática o hace falta híbrida.
  * Formato y cantidad de shaders, para la pantalla de "Preparando shaders".
  * Cómo carga WebView2 (`WebView2Loader.dll`, interfaces `ICoreWebView2*`) y qué hace con el resultado del login.
  * Qué servicios de Microsoft / Xbox usa además del login.
  * Cómo habla con Steam (`steam_api64.dll`).
  * Formatos de datos y dónde guarda partidas y configuración.
* **Fase 1 (Arranque):** el juego llega a su menú principal en el Mac.
* **Fase 2 (Cuenta):** Steam y login de Microsoft funcionando con el flujo del original.
* **Fase 3 (Juego):** partida contra la IA completa, con sonido y controles.
* **Fase 4 (Empaquetado):** `.app` autónomo y firmado.
