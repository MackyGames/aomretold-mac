# Building from source

For developers. If you only want to play, use the `.dmg` from [Releases](https://github.com/MackyGames/aomretold-mac/releases) (see the [README](../README.md)).

## What you need

- A Mac with Apple Silicon and macOS 26 or later.
- Homebrew packages: `brew install cmake ninja sdl2 pkg-config openssl@3 bison flex`
- Python 3 (Pillow is needed only for the icon).
- Apple's [Metal Shader Converter](https://developer.apple.com/metal/shader-converter/) (4.0.4 is the one last checked) and Apple's Command Line Tools.
- Your own Steam copy of the game, to run what you build.

## 1. Clone the repositories side by side

`aomretold-mac` finds `macky-core` at `../macky-core` and `xbox-bridge` at `../xbox-bridge`:

```bash
mkdir MackyGames && cd MackyGames
git clone https://github.com/MackyGames/macky-core
git clone https://github.com/MackyGames/aomretold-mac
git clone https://github.com/MackyGames/xbox-bridge
```

## 2. Build the Xbox sign-in helper

Without it the app is made but cannot sign in to Microsoft:

```bash
cd xbox-bridge && swift build -c release && cd ..
```

## 3. DirectX Shader Compiler (once)

From the folder that holds the three repositories:

```bash
git clone --depth 1 --branch v1.10.2611 --recurse-submodules --shallow-submodules https://github.com/microsoft/DirectXShaderCompiler .deps/DirectXShaderCompiler
cmake -S .deps/DirectXShaderCompiler -B .deps/DirectXShaderCompiler/build -G Ninja -C .deps/DirectXShaderCompiler/cmake/caches/PredefinedParams.cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DENABLE_SPIRV_CODEGEN=OFF -DSPIRV_BUILD_TESTS=OFF -DHLSL_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_TESTS=OFF
cmake --build .deps/DirectXShaderCompiler/build --target dxcompiler -j 6
```

## 4. Build the app

`macky-core` is built as part of this project (`CMakeLists.txt` adds it as a subdirectory). The app ends up in `aomretold-mac/build/`:

```bash
cmake -G Ninja -S aomretold-mac -B aomretold-mac/build && cmake --build aomretold-mac/build
```

The launcher is the Swift skin in `launcher/Main.swift` (the rest is in `macky-core/launcher/`), its helper is `tools/launcher_helper.mm`, and `tools/bundle.py` assembles the app. If you update Metal Shader Converter, delete the build folder first.

Options and paths (CMake cache variables): `MACKY_CORE_DIR`, `AOM_DXC_LIB` (the `libdxcompiler.dylib` above) and `AOM_SIGN_IN` (`XboxSignIn` from `xbox-bridge`).

## Tests

- In `macky-core`: `cmake --build build -j` and `ctest --test-dir build --output-on-failure`. One test, `x64_hybrid_aom`, is a known failure.
- Here: `python3 -m pytest tests`

## Useful switches

- `MACKY_AOM_STATE=<folder>` prepares and plays with another state folder (for tests).
- `AoMLauncher --shots <folder>` draws every state of the launcher.
- `tools/make_app.py` is still there for development: it wraps modules made by hand (`--core`, `--exe`, `--run`, `--shaders`, `--profile`; `--portable` carries the app to another Mac of the same player).

## Rules for test runs

- **Never run a test against your real game profile.** Runs once overwrote a real Steam Cloud profile. Do not point a run at `~/Documents/Games` or Steam's `userdata`, and check that Steam's `cloud_log.txt` shows no upload for AppID 1934680 after a live run.
- The app's own profile lives in `~/Library/Application Support/MackyGames/AoMRetold`.
- The log is `~/Library/Logs/MackyGames/Age of Mythology Retold.log`. It may hold sign-in URLs: never paste it whole.
- What you build holds code translated from the game: never publish it.

More: [build-on-another-mac.md](build-on-another-mac.md), [../AGENTS.md](../AGENTS.md).
