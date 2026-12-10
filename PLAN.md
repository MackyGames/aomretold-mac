# aomretold-mac — Architecture Plan

Native macOS port for Apple Silicon (ARM64) of *Age of Mythology: Retold*, Steam and Microsoft Store / Game Pass versions, built from the user's copy.

---

## 🎯 Goal
Deliver an `Age of Mythology Retold.app` that starts with the user's Steam account, signs in with their Microsoft account the way the original does, and plays the same as on Windows.

---

## 🧱 Ecosystem dependencies
* **`steam-bridge`:** validate game ownership with the Steam client for macOS (Steam edition).
* **Microsoft Store / Game Pass edition (decided 2026-12-06):** `xbox-bridge` downloads and decrypts the MSIXVC package with the user's license and covers `xgameruntime`; its executable is analyzed separately.
* **`xbox-bridge`:** the original uses Edge WebView2 for the Microsoft login window. `xbox-bridge` replaces it with a macOS web view, and also covers the Xbox services the game uses.
* **`macky-core` (formats):** the runtime reads `ShaderCacheDX12.bar` and the `.hlslc` files with `macky::formats::Bar`, `ParseHlslc` and `ParseDxbc` (`macky-core/include/macky/formats/`), because the game cannot ship Python. `tools/prepare_shaders.py` stays as a development tool and format reference (manifest, extraction, conversion with Metal Shader Converter); the `macky_formatos` CLI (`bar list`, `bar extract`, `dxbc info`) is for comparing by hand.
* **`macky-core`:** only if the game ends up going through the Win32 / DirectX layer. To be confirmed after the analysis.

---

## 🚀 Implementation Plan

* **Phase 0 (Analysis of the original):** before writing code, fill in `docs/analisis.md` from `../macky-core/docs/plantilla-analisis.md`, with evidence. When done, each dependency is recorded in the `PLAN.md` of the module that owns it. First things to find out:
  * Executable(s), architecture, imported DLLs and graphics API (DirectX 11 / 12, to verify).
  * How much of the code static recompilation discovers, whether it has protection or runtime-generated code, and how many threads share memory. This decides whether static is enough or hybrid is needed.
  * Shader format and count, for the "Preparing shaders" ("Preparando shaders") screen.
  * How it loads WebView2 (`WebView2Loader.dll`, `ICoreWebView2*` interfaces) and what it does with the login result.
  * Which Microsoft / Xbox services it uses besides login.
  * How it talks to Steam (`steam_api64.dll`).
  * Data formats and where it stores saves and configuration.
* **Phase 1 (Startup):** the game reaches its main menu on the Mac.
* **Phase 2 (Account):** Steam and Microsoft login working with the original's flow.
* **Phase 3 (Game):** a full match against the AI, with sound and controls.
* **Phase 4 (Packaging):** self-contained, signed `.app`.
