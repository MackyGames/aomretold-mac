# aomretold-mac

Primero lee las reglas del org en `../AGENTS.md` y el índice de síntomas en `../macky-core/docs/sintomas.md`.

@../AGENTS.md

## Estado

Fase 0 completada ([docs/analisis.md](docs/analisis.md)). Sin código de juego todavía; el plan está en [PLAN.md](PLAN.md) y lo pendiente en [KANBAN.md](KANBAN.md).

- **Ediciones:** Steam (analizada) y Microsoft Store / Game Pass (decidido 2026-12-06, por analizar).
- **Juego:** *Age of Mythology: Retold*, versión de Steam (AppID `1934680`, buildid `23996698`, `AoMRT_s.exe` PE32+ x64, motor BANG + RelicLink).
- **Referencia de comportamiento:** el ejecutable original de Steam ([regla principal](../AGENTS.md#regla-principal-fidelidad-al-original)).

## Cómo trabajamos

Reglas acordadas con Esteban (importadas del chat de Antigravity `dd11337a`, 2026-11-30).

- **Metodología de `sims2-mac`:** tablero local en [KANBAN.md](KANBAN.md) (Backlog / En progreso / Hecho), commits locales por ahora (sin push) y coordinación constante con `macky-core`: todo lo que sirva a otro port vive allá, no aquí.
- **Commit local por cada cosa confirmada.** Nada queda fuera de commits: cuando un resultado se verifica (tests en verde, prueba en vivo, decisión tomada), se commitea en el repo que corresponda (`aomretold-mac` y/o `macky-core`) y se actualiza el Kanban en el mismo paso. Solo tus archivos: si otra sesión trabaja en `macky-core`, nunca `git add -A` sobre archivos ajenos.
- **El agente principal orquesta.** Conserva el contexto, decide, revisa resultados y mantiene Kanban y docs; el trabajo pesado (desensamblar, inspeccionar binarios, implementar módulos) va a subagentes con un encargo acotado, en paralelo cuando no comparten archivos. Esto ahorra tokens.
- **Verificación antes de dar algo por hecho:** `cmake --build build -j` y `ctest --test-dir build --output-on-failure` en `macky-core`; `python3 -m pytest tests` aquí.
- **Licencias reales:** `steam_bridge` exige `BIsSubscribedApp` desde el arranque (desviación intencional frente a `steam_api64.dll`, que no lo valida en `Init`). Nunca falsificar licencia ni login.
- **Tarjeta y driver (decisión de Esteban, 2026-12-06):** la detección de GPU y driver de `AoMRT_s.exe` no se quita ni se parchea. Se reporta la GPU Apple real (vendor `0x106B`, su VRAM y capacidades) y cada consulta (`D3DKMT*`, versión de driver, `CheckFeatureSupport`) responde de forma coherente y cumpliendo el mínimo del juego. No se finge NVIDIA ni otra marca (`MACKY_DXGI_VENDOR` es solo para pruebas). **Desviación documentada:** si el juego muestra un aviso de "driver desconocido o viejo" que no aplique en Mac, se suprime solo ese aviso y se registra aquí. Detalle estático: `D3DKMTEnumAdapters3`/`2` y `D3DKMTQueryAdapterInfo` se resuelven por `GetProcAddress` sobre `gdi32.dll` (no están en la tabla de imports); `Setupapi.dll` también se carga en ejecución y en el Mac devuelve NULL para que el juego tome su fallback (por confirmar en la corrida real).
- **Disco del juego:** `Teban SD` (no `Teban SSD`). Si no está montado, pedir que lo conecten antes de inspeccionar.

## Cómo correrlo

Pendiente.

## Inicio de sesión de Microsoft

Confirmado en Fase 0: `AoMRT_s.exe` **no carga `WebView2Loader.dll` en proceso**. Abre el flujo de login de Microsoft lanzando `TestWebClient.exe` / `WebClient.exe` mediante `CreateProcessA` (`<url> <targetUrl> <showUrlType>` → imprime URL destino o `USER_CANCEL` por `stdout`). En el Mac se reemplaza por una vista web nativa (`WKWebView`, motor de Safari) que cumple el mismo contrato.

- El login es real: el usuario entra con su propia cuenta, contra los servidores de Microsoft. No se salta ni se falsifica la autenticación.
- El flujo (cuándo aparece, qué muestra, qué pasa si se cancela o falla) se copia del original.
- Ya existe una solución probada con `WKWebView` y persistencia de credenciales (`CredEnumerateW` con filtro `prefijo*`), documentada en [docs/xbox-login-referencia.md](docs/xbox-login-referencia.md).
- Ese reemplazo vive en [`../xbox-bridge`](../xbox-bridge/PLAN.md), porque lo van a usar otros juegos de Microsoft. Este repo solo lo enlaza.

## Hallazgos

Datos que solo sirven para este juego. Lo que le sirva a otro port va en `../macky-core/docs/sintomas.md`.

- **Ubicación de la copia del usuario:** `/Volumes/Teban SD/SteamLibrary/steamapps/common/Age of Mythology Retold` (AppID `1934680`, buildid `23996698`, ~36.6 GB).
- **Binario cifrado en disco (~65 % de `.text`):** 42 309 de 217 816 funciones en `.pdata` (36.7 MB) tienen entropía ~7.9 bits/byte de fábrica (Authenticode Microsoft íntegro, sin SteamStub). Obliga a vía **híbrida x64** en `macky-core` (descifrado en ejecución + caché ARM64 en disco).
- **Arranque real verificado en `X64HybridExecutor` (`macky-core`):** 7 627 647 pasos reales desde `EntryPoint 0x1436f9e70` (motor SIMD SSE..SSE4.2 + AVX 128/256, 2/2 de `_initterm_e`, 14/7 109 de `_initterm`, lee `game.cfg`, `data.bar`, `render.bar`). **`WinMain` está en `0x1401221b0`.** En el inicializador #15 (`0x143709580`) entra al **anti-tamper**, que resuelve exportaciones `Zw*` de `ntdll.dll` recorriendo `PEB->Ldr` y ejecuta una **syscall NT directa** en `0x1438b79cc`. **Anti-tamper atravesado (`macky-core` `de728e9`):** numera las syscalls por el rango por dirección de las exportaciones `Nt*` de `ntdll` (no lee el `mov eax`), usa 52 servicios (memoria virtual, secciones, lista de procesos buscando `lsass.exe`, chequeos de depurador) e instala un gancho en `Wow64PrepareForException` (`0x143896b99`). Ahora llega a **10 382 904 pasos** y para en `__stdio_common_vswprintf_s` (arma `\\.\GLOBALROOT\Device\HarddiskVolume3\…` para releer su propio exe). **Familia `printf` (`macky-core` `a3f0ec4`):** llega a **11 510 806 pasos**; el anti-tamper abre su propio exe con un `CreateFileW` propio (`0x14389b924`) que resuelve `ntdll!RtlDosPathNameToNtPathName_U` por hash FNV-1a (`0x280771943fbb75c2`), no lo encuentra y llama a NULL (`0x14389bc08` → rip 0). **E/S de archivos NT (`macky-core` `1e71383`):** el anti-tamper abre `athens.dat` (no el exe) por `\\.\GLOBALROOT\Device\HarddiskVolume3\…`, crea una sección sobre él y lee su tamaño; llega a **12 019 855 pasos** y para en `kernelbase.dll!GetSystemTime` (`0x1438ad43c`): compara la hora actual con las fechas de `athens.dat` (si el archivo es más nuevo que ahora o el año es anterior a 2005, limpia la bandera `[rbx+0x878]`). **Reloj (`macky-core` `c74f5ba`):** el chequeo de reloj pasa (la bandera sigue en 1) con el reloj virtual anclado a la hora real del host; mapea la vista de `athens.dat` y llega a **13 092 908 pasos**, donde para en `advapi32.dll!SystemFunction036` (`RtlGenRandom`, llamada desde `0x143923601`). **Aleatoriedad (`macky-core` `35b003d`):** `RtlGenRandom` y familia (real por defecto, semilla para pruebas; los pasos no dependen de los bytes) más un arreglo de `VirtualAlloc(NULL)`; llega a **272 915 949 pasos** y para en `0x143778d44` (llamado desde `0x14376bf5c`, justo después de `NtProtectVirtualMemory` + `NtFlushInstructionCache`) con un opcode inválido: el cuerpo de la función sigue cifrado. **Excepciones (`macky-core` `2bc014f`):** confirmado el mecanismo: el anti-tamper copia los bytes de `KiUserExceptionDispatcher`, engancha `Wow64PrepareForException` con `0x143896b99` y su manejador (`0x14377972c`) descifra cada función cifrada al atrapar `#UD` (`C000001D`, mapa en `[0x1453da238]`, descifrado en `0x1438975a8`) y reanuda con `NtContinue` por syscall propia; también atiende `C0000096` (puertos de E/S, mapa `[0x1453da278]`) y la ruta de registros de depuración. AoM no registra VEH. Llega a **273 179 125 pasos** (5 × `C000001D` reanudadas) y para en `NtCreateEvent` (syscall 3, desde la función descifrada `0x14379f2d8`), todavía dentro del inicializador #15. **Objetos NT (`macky-core` `f3d90b8`):** crea y señala eventos y lanza 2 hilos con `NtCreateThreadEx` (inicios `0x1437afe08` y `0x1437abd74` con parámetro `0x2710`; registrados, aún no corren porque el ejecutor tiene un solo hilo invitado); 18 `#UD` más descifrados. Llega a **277 831 813 pasos** y para en `PBLENDVB xmm2, xmm1` (`66 0f 38 10`, SSE4.1 sin VEX) en `0x1436f7455`, ruta SSE4.2 de un mínimo vectorizado de la STL elegida por la bandera ISA `[0x1450dad1c]`.
- **Lectura de formatos en el runtime:** la lógica del BAR v6 y del contenedor DXBC/DXIL (chunks, SFI0, etapa, shader model) y del `.hlslc` vive en `macky-core` como `macky::formats::Bar`, `ParseDxbc` y `ParseHlslc` (C++, con pruebas sintéticas portadas de `tests/test_prepare_shaders.py`). `tools/prepare_shaders.py` se queda como herramienta de desarrollo y referencia del formato (manifiesto, `--extract`, `--convert` con Metal Shader Converter); si cambia el formato, se actualizan los dos. Para mirar un archivo a mano: `macky-core/build/macky_formatos bar list|extract`, `dxbc info`. Este repo aún no tiene build C++.
- **Shaders 100 % DXIL:** 2 964 `.hlslc` en `game/render/ShaderCacheDX12.bar` (28.3 MB, BAR v6 sin compresión): 2 925 SM 6.2 + 39 SM 6.5 (17 con ray query). Cero compilación DXIL en runtime → pre-traducción completa con Metal Shader Converter al instalar. **Prueba masiva con Metal Shader Converter 4.0.3 (2026-11-30):** apuntando a macOS 15 (`--minimum-os-build-version=15.0.0`, obligatorio por texturas `globallycoherent`) convierten **422/2 964**; los otros **2 542** (incluidos los 17 de ray query) fallan todos por la misma causa: usan arreglos de recursos sin límite (bindless) y **ningún `.hlslc` trae root signature embebida** (chunks `SFI0 ISG1 OSG1 PSV0 ILDN HASH DXIL`, sin `RTS0`). El motor arma la root signature en código (`createRootSignature` → `D3D12SerializeRootSignature`); el exe solo trae 34 `RTS0` de shaders internos. Hay que capturarla (en ejecución, desde el puente D3D12, o por ingeniería inversa de `createRootSignature`) y pasarla como JSON a `--root-signature`.
- **Login Xbox probado (sesión previa):** ver [docs/xbox-login-referencia.md](docs/xbox-login-referencia.md) — `AoMRT_s.exe` usa `CreateProcessA` sobre `TestWebClient.exe` / `WebClient.exe` (0 referencias a `WebView2Loader.dll`) y lee credenciales solo con `CredEnumerateW` (`prefijo*`), sin `CredReadW`.
- **Conector Steam:** decisión de Esteban — el puente de `steam_api64.dll` (12 funciones + Steam Input) vive como módulo dentro de `macky-core`, no como repo aparte.

## Abierto

- **Mezclas SSE4.1 sin VEX (próximo muro):** `PBLENDVB`/`BLENDVPS`/`BLENDVPD` (`66 0F 38 10/14/15`) en el intérprete x64.
- **Hilos invitados reales:** AoM ya creó 2 hilos que no corren; cuando espere a uno, el arranque se va a bloquear. Hay que decidir cómo ejecutar hilos en `X64HybridExecutor`.
- **Middleware x64 de terceros:** decidir si **FMOD 2.03.07** se envuelve contra la librería nativa ARM64 de FMOD para macOS (recomendado) o se traduce x64, y cómo resolver **Bink 2** (`bink2w64.dll`) y **PlayFab/Party** (`PlayFabCore`, `PlayFabServices`, `PartyWin`).
- **Pendientes de ejecución:** confirmar ordinales `101`/`102` de `d3d12.dll`, uso real de `D3D11CreateDevice`/`D3DCompile`, mecanismo de carga de `d3d12_agility/D3D12Core.dll` y carga dinámica de `bink2w64.dll`.
