# Memoria de video (VRAM) de AoM Retold en Apple Silicon

Análisis del 2026-12-06 para decidir qué memoria de video le reporta el puente DXGI/D3D12 de `macky-core` a `AoMRT_s.exe` (Steam, buildid `23996698`). Hoy el puente reporta un valor **provisional**: `DedicatedVideoMemory = RAM/2` con tope en `recommendedMaxWorkingSetSize` (`macky-core` `7dde855`, `src/render_core/frontends/dxgi/dxgi_device.cpp:60-95`). `QueryVideoMemoryInfo` todavía no existe (`src/x64_recomp/x64_d3d12_bridge.cpp:661`, solo hay nombre de slot).

Marcas: **[C]** confirmado con la fuente citada. **[S]** supuesto o inferencia; hay que medirlo. `.text` está cifrado en un ~65 %, así que lo que sigue sale de `.rdata` (cadenas), los datos del juego y fuentes públicas, no del código desensamblado.

## 1. Qué lee el juego

Los offsets son de archivo en `AoMRT_s.exe`. Las cadenas `W` son UTF-16.

| Lectura | Evidencia | Estado |
|---|---|---|
| `IDXGIAdapter1::GetDesc1` (dedicada, dedicada de sistema, compartida) | Log de `D3D12Manager::createDevice` en `0x0427f860` "Shared System Mem: %zu", `0x0427f8b0` "Dedicated System Mem: %zu", `0x0427f908` "Dedicated VRAM: %zu", `0x0427f958` "Selected Adapter: %ls", dentro del bloque "GPU Adapter Information" (`0x0427f9a8`). | [C] lee y registra los tres campos |
| `IDXGIAdapter3::QueryVideoMemoryInfo` propio del motor | `0x0427ff10` "Tried to query video memory info before the device was created." (`D3D12Manager.cpp`). Panel de depuración ImGui: `0x0427caa8` "Budget: MB: %lld (GB: %.2f)", `0x0427cac8` "Available: MB: %lld …", `0x0427cae8` "Memory (VRAM)". | [C] el motor tiene su propia consulta de Budget y Available (= Budget − CurrentUsage) |
| Volcado de VRAM cuando falla crear un recurso | `D3D12Texture.cpp`: `0x04289c00` "VRAM Information", `0x04289c70` "Available (MB): %d", `0x04289cc0` "Budget (MB): %d"; lo mismo en `D3D12Buffer.cpp` (`0x0428b2f0`-`0x0428b3b0`) tras `0x0428b280` "ID3D12Device::CreateBuffer failed". | [C] solo para el log de error; [S] no hay reintento con menos calidad |
| D3D12 Memory Allocator (AMD, D3D12MA) | Claves del JSON de estadísticas de D3D12MA en UTF-16, `0x0428a920`-`0x0428af58`: `BudgetBytes`, `UsageBytes`, `MemoryInfo`, `MemoryPools`, `DEFAULT/UPLOAD/READBACK/CUSTOM`, `CacheCoherentUMA`, `TileBasedRenderer`, `DedicatedVideoMemory`, `SharedSystemMemory`, `"Direct3D 12"`. | [C] el motor enlaza D3D12MA |
| Comportamiento de D3D12MA | En el código público, `UpdateBudget` llama `QueryVideoMemoryInfo` para LOCAL y NON_LOCAL y vuelve a consultar cada **30 operaciones** (`ShouldUpdateBudget`: `m_OperationsSinceBudgetFetch >= 30`). Con `IsUMA()` cuenta **todo en LOCAL** (`HeapPropertiesToMemorySegmentGroup`). [D3D12MemAlloc.cpp](https://github.com/GPUOpen-LibrariesAndSDKs/D3D12MemoryAllocator/blob/master/src/D3D12MemAlloc.cpp) | [C] para la librería; [S] que AoM use esa misma versión y si usa `ALLOCATION_FLAG_WITHIN_BUDGET` |
| Telemetría | `0x040ce148`-`0x040ce1c8`: `VideoScore`, `CPUSpeed`, `AvailableVRAM`, `AvailableRAM`, `DeviceVRAM`, `DeviceRAM`, `InstalledRAM`, `DeviceGPU`, `VideoVendorID`, `VideoDeviceID`, `VideoDriverVersion`. Imports `GlobalMemoryStatusEx`, `GetPhysicallyInstalledSystemMemory`, `K32GetProcessMemoryInfo` (`0x05085956`-`0x05085994`). | [C] los envía; [S] `AvailableVRAM` = Budget − Usage y `DeviceVRAM` = `DedicatedVideoMemory` |
| Chequeo de requisitos mínimos | `0x0427ff88` "checkMinimumSpec - AdapterInfo not found", `0x0427e560` "Minspec requirements is not fulfilled!", `0x0427f7a8` "Minimum Desired Driver Version: %ls". El registro `SOFTWARE\Microsoft\DirectX` con `VendorId`, `DeviceId`, `DriverVersion` y `Description` está en `0x04284df0`-`0x04284e78`. | [C] existe; [S] "AdapterInfo" sale de ese registro y compara la versión del driver, no la VRAM |
| AMD AGS / NVAPI | Imports `agsInitialize` y `agsCheckDriverVersion` (`0x05088208`); `nvapi64.dll`, `nvapi_QueryInterface` (`0x03f90b60`-`0x03f90bc0`). | [C] solo versión del driver; con vendor Apple, AGS y NVAPI no aplican |
| `D3DKMTQueryAdapterInfo` / `EnumAdapters2/3` | `0x03f90fa8`-`0x03f90fd8`, junto a `SetupDi*`, `DriverSupportModules`, `UserModeDriverName` y `OpenGLDriverName`. | [S] es un recorrido de módulos del driver (anti-tamper o NVAPI), no una lectura de VRAM |
| `SetVideoMemoryReservation` | Sin cadena (es un método COM). | [S] no se sabe si la llama |

### Decisiones que dependen de esas lecturas

- **Calidad de texturas, 3 niveles.** `Settings.xaml` (en `game/ui/UI.bar`, línea 1303) liga `TextureQualityDropdown` a `Options.OptionGrfxTextureQuality` con Bajo, Medio y Alto. El valor por defecto es `2`, Alto (`game/config/DefaultProfile.xml:166`). [C]
- **Banderas de soporte.** El view model expone `IsMediumTextureQualitySupported` (`0x04722898`) e `IsHighTextureQualitySupported` (`0x04722830`). El XAML no las liga, así que el código las aplica. [C] existen. [S] dependen de la VRAM (de `DedicatedVideoMemory` o del Budget) con umbrales desconocidos. Es la decisión más probable que el número reportado puede cambiar.
- **Cómo se aplica la calidad.** Se descartan mips al cargar. Los comandos de consola `setDropDefaultMips` y `setDropTerrainMips` (`0x041115a0`, `0x041114f0`) existen, igual que las opciones heredadas `optiongrfxskipmipmaplvls` y `optiongrfxlowtextures` (`DefaultProfile.xml:56-57`). [C] existen. [S] Bajo/Medio/Alto equivale a descartar 2/1/0 mips.
- **Sin pool de streaming.** No hay cadenas de pool de streaming, residencia (`MakeResident`, `Evict`, administrador de residencia) ni tope de memoria de texturas. Las únicas que dicen "budget" son de PopcornFX (`CProjectSettingsBudgets`, `0x042ad4c8`), presupuestos de su editor y no del runtime. Lo mismo vale para "Cannot allocate more than 4Gb of GPU memory" (`0x042a85e0`), que es un tope de PopcornFX por buffer. [S] AoM carga las texturas completas (menos los mips descartados) y **no reacciona en vivo** a que el Budget baje.
- **Autodetección (primer arranque).** `hardware_score.xml` (`game/data/Data.bar`, comprimido `alz4`, 280 B) trae estos umbrales:
  - **GPU:** verylow 0, low 5000, medium 20000, high 35000, veryhigh 50000, ultrahigh −1.
  - **CPU:** verylow −1, low 2000, medium 3000, high 3500, veryhigh 4000, ultrahigh −1.

  La telemetría `GraphicsAutoDetect` reporta `GPU_Performance`, `CPU_Performance`, `GPU_Quality` y `CPU_Quality` (`0x040d3118`-`0x040d3158`). [C] los umbrales. [S] El puntaje de CPU son MHz (`CPUSpeed`). El de GPU **no se sabe de dónde sale**: no parece VRAM en MB, porque 50 000 MB no tiene sentido. Puede venir de una mini-prueba o de una tabla por GPU.
- **Aviso de gráficos pesados.** `OptionHeavyGrfxWarning` (`DefaultProfile.xml:274`, `0x040f2b90`). [S] es el aviso de "configuración demasiado alta" de soporte.
- **Negarse a arrancar.** [C] Solo por shader model, `WaveOps`/`Int64ShaderOps` o minspec (`0x0427e250`, `0x0427df40`, `0x0427e060`, `0x0427e560`). No hay ninguna cadena que rechace el arranque por poca VRAM.

### Qué carga el juego

- **Texturas:** formato DDT (`RTS4`) de hasta **4096×4096** con 11-13 mips. Ejemplo: `titan_cerberus_mata_BaseColor.ddt` mide 4096², pesa 22,4 MB y trae `0x0b` en la cabecera. En `ArtGreekTextures.bar` (2 065 texturas, 3,2 GB, sin comprimir) la mediana es 0,7 MB y el p90 2,8 MB. [C]
- **Total en disco:** 29 GB en `game/art`, unos 2-3,7 GB de texturas por civilización (`ArtTerrainTextures.bar` 3,66 GB). Una partida carga solo un subconjunto: las civilizaciones presentes, terreno, naturaleza y compartidas. [C] tamaños; [S] el subconjunto.
- **UI en 4K:** `UI4K.bar` y `UITextureCache4K.bar` con `IsUltraHDAssetsAvailable` / `OptionEnableUltraHDUIAssets`. [S] depende de la resolución o la instalación, no de la VRAM.
- **Sin "texturas Ultra" de alta resolución aparte.** Alto ya es el máximo.

## 2. Requisitos oficiales

Fuente: [Steam appdetails 1934680](https://store.steampowered.com/api/appdetails?appids=1934680&cc=us&l=english). La ficha no menciona texturas 4K ni Ultra.

| | Mínimo | Recomendado |
|---|---|---|
| RAM | 8 GB | 16 GB |
| GPU | GTX 645 (1-2 GB), **Radeon Vega 8 o Iris Graphics 550 (integradas, memoria compartida)** | GTX 970 (4 GB) o RX 570 (4/8 GB) |
| API | DirectX 12 | DirectX 12 |

ComputerBase ([prueba, pág. 2](https://www.computerbase.de/2024-09/age-of-mythology-retold-benchmark-test/2/)) concluye que el consumo de VRAM es bajo: más de 8 GB solo en 3840×2160 con ray tracing, donde 10 GB ayudan, y 6 GB alcanzan en resoluciones bajas sin ray tracing. El juego no trae presets de escritorio; los presets solo aparecen en consola (`ConsoleGraphicsPresets`, oculto en escritorio, `Settings.xaml:1274`). [C]

**Consecuencia:** el mínimo oficial ya incluye GPUs integradas (UMA). El motor fue probado con adaptadores de poca VRAM dedicada y mucha compartida, que es el caso de Apple Silicon. Reportar algo coherente con una GPU integrada es fiel al original.

## 3. Sims, Forza y por qué AoM es distinto

- **Sims 2 (D3D9, 32 bits).** Lee la VRAM por DxDiag y sondea creando texturas hasta `D3DERR_OUTOFVIDEOMEMORY`. Necesitó un presupuesto finito y evitar el desborde de 2 GB en `int` (`macky-core/docs/sintomas.md:69,70,90`). AoM es x64: registra la VRAM con `%zu` y no sondea, así que nada de eso aplica.
- **Forza / VIvid / MetalHorizon (D3D12).** VIvid sugiere `recommendedMaxWorkingSetSize` menos la memoria del título, con piso de 1 536 MiB, y MetalHorizon usa 3/8 de la RAM (`macky-core/docs/vivid-estudio.md:29,325`). VIvid se quedaba sin memoria en Macs de 16 GB: 8,5 GB de copias de texturas sobre 1,7 GB distintos (`vivid-estudio.md:70`). Ese problema viene de que VIvid **copia** texturas de consola; nuestro puente usa los recursos D3D12 directamente y no duplica.
- **Por qué AoM es distinto.**
  - Pide poca VRAM (≤ 8 GB incluso en 4K).
  - Escoge la calidad de texturas una vez, por niveles (descarta mips), y no tiene streaming que se ajuste al Budget.
  - Su mínimo oficial ya es UMA.

  Lo que importa es: (a) no cerrarle la calidad Alta por un número bajo, (b) que Dedicated, Shared y Budget sean coherentes con `UMA = 1`, que el puente ya declara en `CheckFeatureSupport(ARCHITECTURE/ARCHITECTURE1)` (`x64_d3d12_bridge.cpp:1676-1718`), y (c) no inflar un Budget que la RAM real no puede sostener junto con la CPU.

## 4. Realidad de Apple Silicon

- **Memoria unificada.** CPU y GPU comparten la misma RAM física. Con `UMA = TRUE`, Microsoft define que `D3D12_MEMORY_POOL_L0` y `DXGI_MEMORY_SEGMENT_GROUP_LOCAL` son la **misma memoria** y que L1 no existe ([D3D12_MEMORY_POOL](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ne-d3d12-d3d12_memory_pool)). [C] Por eso, en UMA el Budget que cuenta es el de LOCAL. El comentario actual de `include/macky/dxgi/dxgi_device.hpp:29-31` (LOCAL = dedicada, NON_LOCAL = compartida) es el modelo de una GPU discreta y **no cuadra** con `UMA = 1`.
- **`recommendedMaxWorkingSetSize`.** Apple lo define como lo que la GPU puede asignar sin afectar el rendimiento. Medido:
  - 24 GB (M4 Pro): 19,07 GB (79 %).
  - 16 GB (M2 Pro): 12 124 MiB (`vivid-estudio.md:70`).
  - 16 GB (otro): ~10,7 GiB (`dxgi_device.hpp:26`).

  Para los demás tamaños se estima entre 2/3 y 3/4 de la RAM. [C] los tres valores medidos; [S] el resto.
- **`MTLDevice.currentAllocatedSize`.** Son los bytes de GPU del proceso. Es la fuente correcta de `CurrentUsage` (LOCAL). `phys_footprint` es todo el proceso (CPU + GPU) y sirve para calcular el margen. No sirve `virtual_size`: MetalHorizon mostró "87 GB / 32 GB" (`dxgi_device.hpp:31`). [C]
- **RAM de CPU del propio juego más el traductor.** [S] En Windows recomiendan 16 GB de sistema. Calculamos 4-5 GB para el proceso de AoM (simulación, audio FMOD, UI Noesis, datos de `simdata.xml` de 146 MB y `proto.xml`) más ~0,5-1 GB de `X64HybridExecutor` y la caché ARM64 (`.text` de ~60 MB traducido). Para macOS hay que reservar ~3 GB. Total sin GPU: **~8 GB**. Hay que medirlo.
- **Si cree tener más VRAM de la que cabe:** elige Alto y carga todas las texturas. Si GPU + CPU pasan de la RAM física, macOS comprime y pagina a disco, y los recursos que una lista de comandos usa no se pueden paginar mientras corre. Resultado: tirones largos y, en el peor caso, la GPU se cuelga o el sistema mata el proceso. AoM no libera nada al ver Budget < Usage. [S]
- **Si cree tener menos:** se bloquean Medio o Alto (`IsHigh/IsMediumTextureQualitySupported`) y las texturas se ven borrosas sin necesidad. Con lo que pesa AoM (≤ 6 GB a 1440p), eso es pura pérdida en cualquier Mac de 16 GB o más. [S]

## 5. Presupuesto dinámico

- **[C]** D3D12MA consulta el Budget cada 30 operaciones y el motor lo lee para el panel, la telemetría y los logs de error.
- **[S]** No hay ninguna señal de que AoM libere memoria cuando `CurrentUsage > Budget`: no hay residencia ni streaming. Si usa `ALLOCATION_FLAG_WITHIN_BUDGET` de D3D12MA, un Budget por debajo del uso haría que **fallaran las asignaciones** (`E_OUTOFMEMORY`) y el juego terminaría en el volcado "VRAM Information".
- **Decisión:** el Budget se mueve con la memoria real, pero **nunca baja de `CurrentUsage` + 256 MiB** ni de la dedicada reportada. Bajar el Budget no le quita memoria a un juego que no reacciona; solo arriesga fallos. La presión de memoria de macOS se loguea, no se le pasa al juego como castigo.

## 6. Recomendación

### Fórmula

Definiciones:

- `WS` = `recommendedMaxWorkingSetSize`, medido en ejecución.
- `RAM` = `hw.memsize`.
- `GiB` = 2^30 bytes.

```
Dedicated  = clamp(RAM − 8 GiB,  2 GiB,  min(16 GiB, WS − 2 GiB))   (− 32 MiB si cae en potencia de 2 exacta, como hoy)
Shared     = WS − Dedicated
DedicatedSystemMemory = 0

QueryVideoMemoryInfo(LOCAL):
  CurrentUsage = MTLDevice.currentAllocatedSize
  Budget       = clamp(RAM − 3 GiB − cpu_proceso,  max(Dedicated, CurrentUsage + 256 MiB),  WS)
                 cpu_proceso = phys_footprint − currentAllocatedSize  (se recalcula en cada llamada)
  AvailableForReservation = Budget;  CurrentReservation = lo último que pidió SetVideoMemoryReservation (S_OK, sin efecto)
QueryVideoMemoryInfo(NON_LOCAL): todo en 0 (UMA: no existe L1)
```

**Por qué esta fórmula (y no RAM/2 ni WS − proceso):**

1. **`RAM − 8 GiB`** reserva lo que de verdad usan macOS, la CPU del juego y el traductor, así que el número de VRAM es memoria que existe libre para la GPU. RAM/2 sobra en 16 GB (8 GiB sin margen real) y se queda corto en 24 GB (12 frente a los 16 posibles).
2. **Piso de 2 GiB.** Equivale al mínimo oficial (GTX 645 de 2 GB) y mantiene abierta la calidad Media en Macs de 8 GB.
3. **Tope de 16 GiB.** AoM nunca pide más de ~10 GB (4K con ray tracing), así que pasar de 16 no da calidad y lleva al motor a cifras que no se probaron en PC. Es la cifra de una RTX 4080 o RX 7800 XT.
4. **`WS − 2 GiB`** deja la parte compartida (Shared) mayor que 0 y evita que la dedicada sola llene el working set.
5. **El Budget LOCAL refleja todo el pool** porque el puente declara `UMA = 1` y en UMA LOCAL es la RAM del sistema, que es lo que ve una Vega 8 o una Iris en Windows. Nunca baja del uso actual (ver §5).
6. **Respeta la regla del org:** GPU Apple real (`0x106B`), números coherentes entre `GetDesc1`, `QueryVideoMemoryInfo` y `ARCHITECTURE`, y nada fingido: cada byte reportado existe en la máquina.

### Tabla por tamaño de RAM

Valores en GiB. `WS` medido donde se indica; el resto es estimado (~3/4 de la RAM, o 2/3 en 8 GB). El Budget es el inicial, con `cpu_proceso` ≈ 5 GiB [S]. La calidad habilitada es [S]: supone umbrales de ~2 GB para Medio y ~4 GB para Alto, tomados del mínimo (1-2 GB) y el recomendado (GTX 970 de 4 GB).

| RAM | WS | Dedicated | Shared | Budget LOCAL inicial | Calidad de texturas que habilita | Nota de jugabilidad |
|---|---|---|---|---|---|---|
| 8 GB | ~5,3 (est.) | 2,0 | ~3,3 | 2,0 (piso) | Medio | Por debajo de lo recomendado. 1080p, sin ray tracing; Alto puede paginar. |
| 16 GB | 10,7-11,8 (med.) | 8,0 | ~2,7-3,8 | 8,0 | Alto | Alto a 1080p-1440p cabe (≤ 6 GB). Vigilar paginación en 4K. |
| 18 GB | ~13,5 | 10,0 | ~3,5 | 10,0 | Alto | — |
| 24 GB | 19,07 (med.) | 16,0 | 3,07 | 16,0 | Alto | Mac de referencia (M4 Pro). Margen amplio. |
| 32 GB | ~24 | 16,0 | ~8 | ~24 (= WS) | Alto | — |
| 36 GB | ~27 | 16,0 | ~11 | ~27 | Alto | — |
| 48 GB | ~36 | 16,0 | ~20 | ~36 | Alto | — |
| 64 GB | ~48 | 16,0 | ~32 | ~48 | Alto | — |
| 128 GB | ~96 | 16,0 | ~80 | ~96 | Alto | — |

Diferencia con el valor provisional (RAM/2): en 16 GB da lo mismo (8 GiB). En 24 GB sube de 12 a 16. Desde 32 GB la dedicada queda en 16 en vez de crecer sin tope. En 8 GB baja de 4 a 2, para que no se elija Alto donde no cabe. El cambio grande está en `QueryVideoMemoryInfo`: LOCAL = todo el pool UMA y NON_LOCAL = 0.

## 6b. Resolución: qué pantalla debe ver AoM

Hoy `IDXGIOutput` reporta los modos nativos de la pantalla (por ejemplo 3600×2338 en el MacBook Pro de 14"). En Sims 2 la regla es "escritorio virtual = ventana, con el aspecto de su pantalla".

### Qué hace el juego

- **Solo hay ventana o ventana sin bordes, no pantalla completa exclusiva.** [C]
  - `Settings.xaml:1183-1189` (`DisplayModeDropdown`) tiene solo `STR_SW_WINDOWED` (0) y `STR_SW_BORDERLESS` (1), ligados a `Options.OptionGrfxWindowMode`.
  - Por defecto es `optiongrfxwindowmode = 1`, sin bordes (`DefaultProfile.xml:51`).
  - El exe no importa `ChangeDisplaySettings*` ni `EnumDisplaySettings*`: nunca cambia el modo del escritorio. [C, por ausencia en la tabla de imports]
- **Tamaño de la ventana sin bordes.**
  - Importa `MonitorFromWindow`, `GetMonitorInfoW`, `GetDpiForMonitor`, `SetProcessDpiAwareness`, `GetClientRect`, `SetWindowPos` y `AdjustWindowRect(Ex)` (`0x05087ada`, `0x05087aee`, `0x0429b188`, `0x0429b0f8`). [C]
  - Deja de lado el `optiongrfxres = "1024 x 768"` del perfil (`DefaultProfile.xml:50`), que solo aplica en modo ventana. [S]
  - **[S]** En modo sin bordes, la ventana toma el rectángulo del monitor (`rcMonitor`) en píxeles físicos, porque se declara consciente de DPI. La resolución por defecto es entonces **la del escritorio actual**, no la más alta de la lista ni un preset.
- **La lista de tamaños solo existe en modo ventana.** `WindowSize` (`AvailableWindowSizes`, `Settings.xaml:1192-1210`) solo es visible cuando `IsWindowedMode` es verdadero. [C] [S] La lista sale de los modos de `IDXGIOutput::GetDisplayModeList` o de tamaños menores que el monitor. Hay que confirmarlo con el log de `EnumOutputs`.
- **Escala de render.**
  - Hay un combo `ResolutionScale` (`AvailableResolutionScales`, `Settings.xaml:1213-1239`). Queda deshabilitado si el antialiasing es FSR. [C]
  - El perfil trae `OptionGrfxResolutionScale = 1.0` y `OptionGrfxSuperSample = 1.0`, con supermuestreo aparte (`DefaultProfile.xml:159-160`). [C]
- **Escaladores.**
  - **FSR 2:** el antialiasing ofrece Ninguno, FXAA, TAA y FSR (`Settings.xaml:1548-1568`), con calidades Calidad, Balanceado, Rendimiento y Ultra Rendimiento (`:1645-1652`). El exe lleva FSR 2 enlazado estático: `ffxFsr2ContextCreate`, `ffxFsr2GetRenderResolutionFromQualityMode`, `ffxFsr2GetInterfaceDX12` (`0x05082064`-`0x0508215d`). [C]
  - **DLSS:** está comentado en el XAML ("DISABLED until we have time to implement it", `:1561-1566`) y no se instala `nvngx`. [C]
  - **XeSS:** no aparece. [C]
  - **Por defecto:** `OptionAntiAliasing = 0` (sin antialiasing), `OptionFSR = true` y `OptionFSRQuality = 0` (`DefaultProfile.xml:204,220-221`). [C]
- **UI.**
  - Hay una UI 4K con `UI4K.bar` y `UITextureCache4K.bar`, que se activa con `IsUltraHDAssetsAvailable` / `OptionEnableUltraHDUIAssets`, más `OptionUIHudScale` (`DefaultProfile.xml:70,175`). [C]
  - [S] La UI (Noesis) se dibuja a la resolución de salida. La escala de render y FSR solo bajan la escena 3D.

### Cómo se combina con la VRAM

[S] Los render targets crecen con los píxeles de render. Con un G-buffer, TAA/FSR 2 y postproceso, unos 100-150 bytes por píxel dan estas cifras:

| Pantalla | Píxeles | Render targets |
|---|---|---|
| 3024×1964 | 5,9 MP | ~0,6-0,9 GB |
| 3456×2234 | 7,7 MP | ~0,8-1,2 GB |
| 3840×2160 | 8,3 MP | ~0,8-1,2 GB |
| 5120×2880 | 14,7 MP | ~1,5-2,2 GB |

Las texturas no dependen de la resolución, salvo la UI 4K. ComputerBase pone el techo en ≤ 8 GB en 4K sin ray tracing (§2).

Todo cabe en la dedicada de §6 en cualquier Mac de 16 GB o más. En 8 GB, una pantalla 5K a escala 1.0 se come la mitad del piso de 2 GiB. En Apple Silicon el límite real a esas resoluciones es el rendimiento de la GPU, no la memoria. Para eso el juego ya trae su propia escala de render y FSR 2.

### Recomendación

**El escritorio virtual de Windows es la pantalla donde está la ventana, a la resolución nativa del panel en píxeles.**

- **Modo actual**, que es el mismo valor en `IDXGIOutput::GetDesc`, en `DesktopCoordinates` y en el `rcMonitor` de `GetMonitorInfoW`: el modo nativo del panel en píxeles (`CGDisplayMode` nativo, `pixelWidth` × `pixelHeight`).
  - No el backing store escalado de macOS: 3600×2338 en "Más espacio" del 14" es más grande que el panel de 3024×1964 y se renderiza para luego reducirse.
  - Tampoco la resolución en puntos.
- **`GetDpiForMonitor`:** 96 × `backingScaleFactor`, o sea 192 en Retina, para que la UI y el `OptionUIHudScale` escalen como en un portátil de Windows con 200 %.
- **Lista de modos** (`GetDisplayModeList`):
  - Primero el nativo.
  - Después los modos HiDPI y escalados que macOS ofrece para esa pantalla, en píxeles, con el aspecto del panel, de mayor a menor.
  - Más 1920×1080 y 1280×720, solo si el aspecto es 16:9.
  - Todo a la frecuencia real (60/120 Hz ProMotion).
  - Nada mayor que el nativo.

  Esa lista solo alimenta los tamaños del modo ventana.
- **El juego no recibe ningún modo "rebajado" para ganar rendimiento.** La palanca es la escala de render o FSR 2 del propio menú, que deja la UI nítida a resolución nativa y baja solo la escena 3D. Eso es fidelidad al original. Mentir con la resolución del escritorio dejaría la UI borrosa y a Noesis con otro aspecto.
- **Modo ventana:** igual que la regla de Sims 2, la ventana de macOS es el "monitor" en tamaño de cliente, y el escritorio virtual conserva el aspecto de la pantalla.

| Pantalla | Modo actual reportado | Lista (de mayor a menor) | Sugerencia en el menú del juego (no se fuerza) |
|---|---|---|---|
| MacBook Pro 14" (panel 3024×1964, 120 Hz) | 3024×1964 | 3024×1964, 2560×1662\*, 2048×1330\*, 1512×982 | FSR 2 Calidad o escala ~0,75 |
| MacBook Pro 16" (panel 3456×2234, 120 Hz) | 3456×2234 | 3456×2234, 2992×1934\*, 2560×1654\*, 1728×1117 | FSR 2 Calidad o Balanceado |
| Monitor 4K (3840×2160) | 3840×2160 | 3840×2160, 2560×1440, 1920×1080, 1280×720 | FSR 2 Calidad |
| Monitor 5K (5120×2880) | 5120×2880 | 5120×2880, 3840×2160, 2560×1440, 1920×1080, 1280×720 | FSR 2 Balanceado o Rendimiento; en Macs de 8 GB, escala ≤ 0,67 |

\* Valores de ejemplo. Los reales salen de `CGDisplayCopyAllDisplayModes` con `kCGDisplayShowDuplicateLowResolutionModes`. [S]

**Por qué el panel nativo y no el backing store ni la ventana en puntos:**

- Renderizar por encima del panel es trabajo que se tira.
- Reportar puntos (1512×982) dejaría la UI 4K y el texto de Noesis a media resolución en una pantalla Retina, peor que en Windows.
- Con el nativo, AoM ve lo mismo que en un portátil de Windows de alta densidad, y su propia escala de render y FSR 2 dan la jugabilidad.

**Qué medir:**

1. Si en modo sin bordes llama `EnumOutputs`/`GetDisplayModeList` o solo `GetMonitorInfoW` (RIP del llamador).
2. El tamaño del swapchain que crea por defecto.
3. Qué contiene `AvailableWindowSizes` y `AvailableResolutionScales`.
4. Cuadros por segundo en 1v1 y 4v4 a 1,0, 0,75 y FSR 2 Calidad en el 14" y en 5K.
5. `currentAllocatedSize` a cada resolución, para fijar los bytes por píxel supuestos.

## 7. Qué medir en la primera corrida real

Lo que debe loguear el puente:

1. **Cada llamada a `GetDesc`, `GetDesc1`, `GetDesc3` y `QueryVideoMemoryInfo`:** grupo de segmentos, valores devueltos, RIP del llamador y conteo por segundo. Confirma quién lee qué y cada cuánto (¿30 operaciones de D3D12MA?).
2. **`SetVideoMemoryReservation`** (argumentos) y si llaman `RegisterVideoMemoryBudgetChangeNotificationEvent`.
3. **`CheckFeatureSupport(ARCHITECTURE/ARCHITECTURE1)`** y qué devolvimos.
4. **Cada segundo:**
   - `currentAllocatedSize`, `phys_footprint` y el `cpu_proceso` derivado;
   - eventos de presión de memoria (`DISPATCH_SOURCE_TYPE_MEMORYPRESSURE`);
   - `pageouts` y `swapouts` de `vm_stat`.

   Con esto se fijan los 8 GiB de reserva y los 5 GiB de CPU supuestos.
5. **Totales por tipo de heap** (`CreateCommittedResource`/`CreateHeap`: DEFAULT, UPLOAD, READBACK) en menú, partida 1v1 y partida 4v4 de 8 civilizaciones, en Bajo/Medio/Alto. Así sale el consumo real por calidad.
6. **Lo que imprime el juego:**
   - "GPU Adapter Information" (Dedicated, Shared, Selected Adapter);
   - "VRAM Information" si aparece;
   - "checkMinimumSpec - AdapterInfo not found" o "Minspec requirements is not fulfilled". **Riesgo:** con vendor Apple y sin claves en `SOFTWARE\Microsoft\DirectX` del registro emulado, puede faltar `DriverVersion` y caer en ese camino.
7. **Autodetección del primer arranque:** el `OptionGrfxTextureQuality` y demás `OptionGrfx*` que el juego escribe en el perfil del usuario, y si Medio o Alto salen deshabilitados en el menú.
8. **Barrido de umbrales:** con `MACKY_DXGI_DEDICATED_MB` en 1024, 1536, 2048, 3072, 4096 y 6144, anotar cuándo se habilitan Medio y Alto. Esto confirma o descarta que las banderas dependan de la dedicada. Repetir fijando el Budget (variable nueva, p. ej. `MACKY_DXGI_BUDGET_MB`) para ver si dependen del Budget.
9. **Reacción al Budget:** forzar un Budget menor que `CurrentUsage` en plena partida y ver si baja el uso (no se espera) o si aparecen `E_OUTOFMEMORY` (lo que indicaría `WITHIN_BUDGET`).

## 8. Confirmado frente a supuesto

**Confirmado:**

- El juego lee `GetDesc1` (dedicada, dedicada de sistema y compartida) y lo registra.
- Tiene su propia consulta de Budget y Available.
- Enlaza D3D12MA, que en UMA cuenta todo en LOCAL y refresca el Budget cada 30 operaciones.
- Telemetría: `AvailableVRAM` y `DeviceVRAM`.
- Hay 3 niveles de texturas, con Alto por defecto y banderas `IsMedium/IsHighTextureQualitySupported`.
- Descarta mips (`setDropDefaultMips`/`setDropTerrainMips`).
- Umbrales de `hardware_score.xml`.
- Texturas de hasta 4096² y 29 GB de arte.
- Requisitos de Steam (el mínimo incluye integradas).
- ComputerBase mide ≤ 8 GB salvo 4K con ray tracing.
- En UMA, LOCAL = L0 = RAM del sistema (Microsoft).
- El puente ya declara `UMA = 1`.
- `WS` de 24 GB = 19,07 GB.

**Supuesto (falta medir):**

- Que las banderas de calidad dependan de la VRAM, y con qué umbrales (~2/~4 GB).
- Que Bajo/Medio/Alto equivalgan a descartar 2/1/0 mips.
- Que no haya streaming ni reacción a un Budget menor.
- El origen del puntaje de GPU de la autodetección.
- ~5 GiB de CPU del proceso y 3 GiB de macOS.
- `WS` para 8, 18, 32, 36, 48, 64 y 128 GB.
- Si usa `SetVideoMemoryReservation` o `WITHIN_BUDGET`.
- Que "AdapterInfo" salga del registro de DirectX.
