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

El original abre una ventana de Edge WebView2 para iniciar sesión con la cuenta de Microsoft. En el Mac hay que reemplazarla por una vista web nativa (WKWebView) que el juego vea como si fuera WebView2.

- El login es real: el usuario entra con su propia cuenta, contra los servidores de Microsoft. No se salta ni se falsifica la autenticación.
- El flujo (cuándo aparece, qué muestra, qué pasa si se cancela o falla) se copia del original.
- Ese reemplazo vive en [`../xbox-bridge`](../xbox-bridge/PLAN.md), porque lo van a usar otros juegos de Microsoft. Este repo solo lo enlaza.

## Hallazgos

Datos que solo sirven para este juego. Lo que le sirva a otro port va en `../macky-core/docs/sintomas.md`.

Ninguno todavía.

## Abierto

- **Stack del port:** se decide después de la Fase 0 ([plantilla](../macky-core/docs/plantilla-analisis.md)). Al terminarla, cada dependencia queda con dueño en `macky-core`, `steam-bridge` o `xbox-bridge` (paso 4 de [Juego nuevo](../macky-core/AGENTS.md#juego-nuevo)).
