# Reference: Xbox login with WKWebView (Safari) and credential persistence

Finding recovered from the previous Claude Code session (*"Instalación y configuración AoE Retold"*), tested successfully on *AoE 2 DE*, *AoM Retold* and *AoE 3 DE*.

## 1. How the original game opens the login (`WebClient.exe` / `TestWebClient.exe`)

Instead of requiring the whole flow to happen inside `WebView2Loader.dll` in the main process, the *Age of Empires / Mythology* games launch a helper subprocess (`WebClient.exe` / `TestWebClient.exe`) with a simple command-line and `stdout` contract:

- **Arguments:** `<url> <targetUrl> <showUrlType>`
- **Expected behavior:**
  1. Open `<url>` in a web view.
  2. Watch server navigations and redirects until a URL starts with `<targetUrl>` (case-insensitive).
  3. Write that full URL to `stdout` **without a trailing newline** (`Console.Out.Write`) before the page can redirect or strip the parameters (such as `code=...`).
  4. If the user closes the window before completing the login, write `USER_CANCEL` to `stdout`.

## 2. Native solution on macOS (`XboxLogin.swift`)

Tested implementation with `AppKit` + `WebKit` (`WKWebView`, Safari's engine):

- Uses `WKWebViewConfiguration` with `websiteDataStore = .default()` to keep the Microsoft session across launches.
- Waits **2.5 s** before showing the window (`makeKeyAndOrderFront`): if the session is already remembered, the redirect happens silently without showing a window to the user.
- Intercepts the target URL both in `webView(_:decidePolicyFor:decisionHandler:)` and in `webView(_:didReceiveServerRedirectForProvisionalNavigation:)`.
- When the window closes (`windowWillClose`), it returns `USER_CANCEL`.
- In the logs it redacts `code=[^&]+` → `code=<oculto>` so OAuth tokens are not exposed.

### Integration in the native port (`xbox-bridge` + `macky-core`)

No Wine and no intermediate `WebClient.exe`:
1. When the game (run by `macky-core`) calls `CreateProcessW` on `WebClient.exe` / `TestWebClient.exe` with `stdout` redirected to a pipe, the shim intercepts the call and delegates to `xbox-bridge`.
2. `xbox-bridge` runs the native `WKWebView` view (same logic as `XboxLogin.swift`) and returns the captured URL or `USER_CANCEL` directly to the `stdout` pipe of the simulated child process.
3. Phase 0 will confirm whether *AoM Retold* uses only `WebClient.exe` / `TestWebClient.exe` or also loads `WebView2Loader.dll` in process.

## 3. Xbox session persistence (`CredEnumerateW`)

During the earlier tests we found that the Xbox/XAL library stores the device key in the Windows Credential Manager (`advapi32.dll`) and looks it up at startup with `CredEnumerateW(filter, flags, &count, &creds)`.

- **Critical detail:** the game passes a filter with a prefix wildcard (e.g. `prefijo*`) that must be compared case-insensitively (`_wcsnicmp` if it ends in `*`, `_wcsicmp` if it is exact).
- If `CredEnumerateW` does not support the prefix filter and returns `ERROR_NOT_FOUND`, the Xbox library creates a new key and signs out on every launch.
- **Requirement for `macky-core` (`win32_shims` / `advapi32`):** implement `CredWriteW`, `CredReadW`, `CredEnumerateW` (with full `prefijo*` filter support), `CredDeleteW` and `CredFree`, backed by the macOS Keychain or secure per-game local storage.
