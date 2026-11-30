# aomretold-mac

Primero lee las reglas del org en `../macky-core/AGENTS.md` y el índice de síntomas en `../macky-core/docs/sintomas.md`.

@../macky-core/AGENTS.md

## Estado

Recién creado, sin código. El plan está en [PLAN.md](PLAN.md) y lo pendiente en [KANBAN.md](KANBAN.md). Lo primero es la Fase 0: analizar el ejecutable original antes de decidir el stack.

- **Juego:** *Age of Mythology: Retold*, versión de Steam, de la copia del usuario.
- **Referencia de comportamiento:** el ejecutable original de Steam. No hay una reimplementación abierta de base, así que todo sale del original ([regla principal](../macky-core/AGENTS.md#regla-principal-fidelidad-al-original)).

## Cómo correrlo

Pendiente.

## Inicio de sesión de Microsoft

El original abre el flujo de login de Microsoft mediante un ayudante web (`WebClient.exe` / `TestWebClient.exe` basado en Edge WebView2; por confirmar en Fase 0 si también carga `WebView2Loader.dll` en proceso). En el Mac se reemplaza por una vista web nativa (`WKWebView`, motor de Safari) que cumple el mismo contrato.

- El login es real: el usuario entra con su propia cuenta, contra los servidores de Microsoft. No se salta ni se falsifica la autenticación.
- El flujo (cuándo aparece, qué muestra, qué pasa si se cancela o falla) se copia del original.
- Ya existe una solución probada con `WKWebView` y persistencia de credenciales (`CredEnumerateW` con filtro `prefijo*`), documentada en [docs/xbox-login-referencia.md](docs/xbox-login-referencia.md).
- Ese reemplazo vive en [`../xbox-bridge`](../xbox-bridge/PLAN.md), porque lo van a usar otros juegos de Microsoft. Este repo solo lo enlaza.

## Hallazgos

Datos que solo sirven para este juego. Lo que le sirva a otro port va en `../macky-core/docs/sintomas.md`.

- **Ubicación de la copia del usuario:** según `~/Library/Application Support/Steam/steamapps/libraryfolders.vdf`, *Age of Mythology: Retold* (Steam AppID `1934680`, ~36.6 GB) está instalado en `/Volumes/Teban SD/SteamLibrary` (pendiente montar `Teban SD` para correr la Fase 0).
- **Login Xbox probado (sesión previa):** ver [docs/xbox-login-referencia.md](docs/xbox-login-referencia.md) — contrato `WebClient.exe <url> <targetUrl> <showUrlType>` → `WKWebView` + soporte de filtro por prefijo en `CredEnumerateW` (`advapi32.dll`) para no perder la sesión al reiniciar.

## Abierto

- **Stack del port:** se decide después de la Fase 0 ([plantilla](../macky-core/docs/plantilla-analisis.md)). Al terminarla, cada dependencia queda con dueño en `macky-core`, `steam-bridge` o `xbox-bridge` (paso 4 de [Juego nuevo](../macky-core/AGENTS.md#juego-nuevo)).
