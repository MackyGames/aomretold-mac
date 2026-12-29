# Play on another Mac, and build the app

## For a player
Open *Age of Mythology Retold.app*. It finds the copy that Steam installed, says what is missing and prepares it; no Terminal and no commands. Everything made from the game stays on that Mac.

- Apple chip, macOS 26 or later. The app asks for Apple's Command Line Tools through Apple's own installer if they are not there.
- The Windows files of the game, downloaded by Steam (buildid 26901076 is the one tested), and Steam open and signed in.
- About 8 GB free. Pause, quit or a power cut keep what is finished; only the capture (step 2 of 4) starts again.
- **Metal Shader Converter:** Apple's, and the app does not carry it ([macky-core#151](https://github.com/MackyGames/macky-core/issues/151)). Without it the pictures step stops and says so.
- With 16 GB, start in Options > Graphics at resolution scale 50 % and the lowest textures.

What each step does: the header of `tools/launcher_helper.mm` and [macky-core/docs/launcher.md](https://github.com/MackyGames/macky-core/blob/main/docs/launcher.md#the-list-of-steps).

| Measured | Capture | DLLs | Exe |
|---|---|---|---|
| M4 Pro, 24 GB | about 12 min | | 26 min with 11 jobs |
| M4, 16 GB | 743 s | 506 s | 3,613 s with 4 jobs, 4.4 GB at most |

## For who builds the app
1. `brew install cmake ninja sdl2 pkg-config openssl@3 bison flex`, Python 3 with Pillow (only for the icon) and Metal Shader Converter 4.0.4.
2. `macky-core`, `aomretold-mac` and `xbox-bridge` side by side, and `swift build -c release` in `xbox-bridge` (the Xbox sign-in; without it the app is made but cannot sign in).
3. DirectX Shader Compiler, once:
```bash
git clone --depth 1 --branch v1.10.2611 --recurse-submodules --shallow-submodules https://github.com/microsoft/DirectXShaderCompiler .deps/DirectXShaderCompiler
cmake -S .deps/DirectXShaderCompiler -B .deps/DirectXShaderCompiler/build -G Ninja -C .deps/DirectXShaderCompiler/cmake/caches/PredefinedParams.cmake -DCMAKE_BUILD_TYPE=Release -DENABLE_SPIRV_CODEGEN=OFF -DSPIRV_BUILD_TESTS=OFF -DHLSL_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_TESTS=OFF
cmake --build .deps/DirectXShaderCompiler/build --target dxcompiler -j 6
```
4. The app, in `aomretold-mac/build/`:
```bash
cmake -G Ninja -S aomretold-mac -B aomretold-mac/build && cmake --build aomretold-mac/build
```
`-DAOM_ICON_EXE=<AoMRT_s.exe>` gives it the game's icon; that app is for this Mac only. `MACKY_AOM_STATE=<folder>` prepares and plays with another state folder (tests), and `AoMLauncher --shots <folder>` draws every state of the launcher.

`tools/make_app.py` is still there for development: it wraps modules made by hand.

Known problem: about 2 in 20 starts closed right before the menu. The log is `~/Library/Logs/MackyGames/Age of Mythology Retold.log`: it may hold sign-in URLs, never paste it whole.
