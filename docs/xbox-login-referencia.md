# Referencia: Login de Xbox con WKWebView (Safari) y persistencia de credenciales

Hallazgo recuperado de la sesión previa de Claude Code (*"Instalación y configuración AoE Retold"*), probado con éxito en *AoE 2 DE*, *AoM Retold* y *AoE 3 DE*.

## 1. Cómo abre el login el juego original (`WebClient.exe` / `TestWebClient.exe`)

En lugar de requerir que todo el flujo ocurra dentro de `WebView2Loader.dll` en el proceso principal, los juegos de *Age of Empires / Mythology* lanzan un subproceso ayudante (`WebClient.exe` / `TestWebClient.exe`) con un contrato simple por línea de comandos y `stdout`:

- **Argumentos:** `<url> <targetUrl> <showUrlType>`
- **Comportamiento esperado:**
  1. Abrir `<url>` en una vista web.
  2. Vigilar las navegaciones y redirecciones del servidor hasta que una URL comience por `<targetUrl>` (insensible a mayúsculas).
  3. Escribir esa URL completa en `stdout` **sin salto de línea final** (`Console.Out.Write`) antes de que la página pueda redirigir o limpiar los parámetros (como `code=...`).
  4. Si el usuario cierra la ventana antes de completar el login, escribir `USER_CANCEL` en `stdout`.

## 2. Solución nativa en macOS (`XboxLogin.swift`)

Implementación probada con `AppKit` + `WebKit` (`WKWebView`, motor de Safari):

- Usa `WKWebViewConfiguration` con `websiteDataStore = .default()` para conservar la sesión de Microsoft entre arranques.
- Espera **2.5 s** antes de mostrar la ventana (`makeKeyAndOrderFront`): si la sesión ya está recordada, la redirección ocurre en silencio sin mostrar ventana al usuario.
- Intercepta la URL destino tanto en `webView(_:decidePolicyFor:decisionHandler:)` como en `webView(_:didReceiveServerRedirectForProvisionalNavigation:)`.
- Al cerrar la ventana (`windowWillClose`), entrega `USER_CANCEL`.
- En los logs redacta `code=[^&]+` → `code=<oculto>` para no exponer tokens OAuth.

### Integración en el port nativo (`xbox-bridge` + `macky-core`)

Sin Wine ni `WebClient.exe` intermedio:
1. Cuando el juego (ejecutado por `macky-core`) llame a `CreateProcessW` sobre `WebClient.exe` / `TestWebClient.exe` con `stdout` redirigido a un pipe, el shim intercepta la invocación y delega a `xbox-bridge`.
2. `xbox-bridge` ejecuta la vista `WKWebView` nativa (misma lógica de `XboxLogin.swift`) y devuelve la URL capturada o `USER_CANCEL` directamente al pipe de `stdout` del proceso hijo simulado.
3. En la Fase 0 se confirmará si *AoM Retold* usa únicamente `WebClient.exe` / `TestWebClient.exe` o si además carga `WebView2Loader.dll` en proceso.

## 3. Persistencia de sesión de Xbox (`CredEnumerateW`)

Durante las pruebas previas se descubrió que la librería de Xbox/XAL guarda la llave del dispositivo en el Administrador de Credenciales de Windows (`advapi32.dll`) y la busca al arrancar con `CredEnumerateW(filter, flags, &count, &creds)`.

- **Detalle crítico:** el juego pasa un filtro con comodín de prefijo (ej. `prefijo*`) que debe compararse sin distinguir mayúsculas (`_wcsnicmp` si termina en `*`, `_wcsicmp` si es exacto).
- Si `CredEnumerateW` no soporta filtro de prefijo y devuelve `ERROR_NOT_FOUND`, la librería de Xbox crea una llave nueva y cierra la sesión en cada arranque.
- **Requisito para `macky-core` (`win32_shims` / `advapi32`):** implementar `CredWriteW`, `CredReadW`, `CredEnumerateW` (con soporte completo de filtro `prefijo*`), `CredDeleteW` y `CredFree`, respaldados por el Llavero de macOS (Keychain) o almacenamiento local seguro por juego.
