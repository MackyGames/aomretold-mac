# Build and run on another Mac

For a player with their own copy of the game on Steam. Everything translated from the game is made on that Mac, from that copy, and is never shared or put in a repo. The commands come from the build scripts used on the M4 Pro (24 GB); **the whole sequence was done once on another Mac (MacBook Pro M4, 16 GB, 2026-12-27), up to the game's Welcome screen; a match there is not tried yet**.

## 1. What it needs
- Apple chip, macOS 26 or later, and Apple's Command Line Tools (`xcode-select --install`, about 1.3 GB). **Full Xcode is not needed.**
- `brew install cmake ninja sdl2 pkg-config openssl@3 bison flex`, and Python 3 with Pillow (`make_app.py` draws the icon).
- [Metal Shader Converter](https://developer.apple.com/metal/shader-converter/) 4.0.4, which installs `/usr/local/lib/libmetalirconverter.dylib`.
- Steam for Mac open, signed in with the account that owns the game. The Windows files of the game on a disk (buildid 26901076 is the one tested; with another one, update the game in Steam first).
- About 15 GB free for sources, objects and modules (estimate; the executable alone leaves 4.9 GB of work files and a 1.6 GB module).

## 2. Repos, side by side in one folder
`macky-core`, `aomretold-mac` and `xbox-bridge`. `macky-core` (`5bf6734` or later) and `xbox-bridge` on `main`; `aomretold-mac` on `feat/portable-app` until its pull request is merged.

## 3. DirectX Shader Compiler
```bash
git clone --depth 1 --branch v1.10.2611 --recurse-submodules --shallow-submodules https://github.com/microsoft/DirectXShaderCompiler .deps/DirectXShaderCompiler
cmake -S .deps/DirectXShaderCompiler -B .deps/DirectXShaderCompiler/build -G Ninja -C .deps/DirectXShaderCompiler/cmake/caches/PredefinedParams.cmake -DCMAKE_BUILD_TYPE=Release -DENABLE_SPIRV_CODEGEN=OFF -DSPIRV_BUILD_TESTS=OFF -DHLSL_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_TESTS=OFF
cmake --build .deps/DirectXShaderCompiler/build --target dxcompiler -j 6
```

## 4. macky-core and the sign-in window
```bash
cmake -S macky-core -B macky-core/build -DCMAKE_BUILD_TYPE=Release
cmake --build macky-core/build -j 6
(cd xbox-bridge && swift build -c release)
```
The configure step may say `Metal compiler not used`, which is fine; it must say that it found Metal Shader Converter, DirectX Shader Compiler and OpenSSL. `ctest --test-dir macky-core/build -j 4 --timeout 300`: only `x64_hybrid_aom` is expected to fail.

## 5. Variables for the rest
```bash
export GAME="/Volumes/<disk>/SteamLibrary/steamapps/common/Age of Mythology Retold"
export RUN="$HOME/Library/Caches/macky/aom"; mkdir -p "$RUN/native" "$RUN/dlls-m4" "$RUN/work" "$RUN/first-profile" "$RUN/shader_cache"
```

## 6. DLL modules (minutes)
```bash
for d in ucrtbase fmod fmodstudio libHttpClient.Win32 PlayFabCore.Win32 PlayFabServices.Win32 PartyWin; do macky-core/build/macky_recomp "$GAME/$d.dll" --dll-cache "$RUN/dlls-m4" --work-dir "$RUN/work/$d" --jobs 4; done
```

## 7. Snapshot of the decrypted code
About 65 % of the exe's code is encrypted on disk; the game decrypts it by itself while it starts. This run starts it without a window, stops after 28e9 steps and writes that code. The game's real start-up runs, with its real license check.
```bash
cd macky-core && env MACKY_AOM_EXE="$GAME/AoMRT_s.exe" MACKY_MSGBOX=ok MACKY_X64_AOM_D3D12=1 MACKY_X64_AOM_PROFILE="$RUN/first-profile" MACKY_X64_DLL_MODULES="$RUN/dlls-m4" MACKY_X64_AOM_STEPS=28000000000 MACKY_X64_SNAPSHOT="$RUN/snapshot.bin" SteamAppId=1934680 ./build/test_x64_hybrid aom > "$RUN/snapshot.log" 2>&1; grep "code snapshot" "$RUN/snapshot.log"; cd ..
```
It must say `written`. Ours has 14,921 ranges and 43.4 MB; much less means that it stopped too early.

## 8. Game module (long)
```bash
macky-core/build/macky_recomp "$GAME/AoMRT_s.exe" --image-snapshot "$RUN/snapshot.bin" --out "$RUN/native/aom-snap-m4.dylib" --work-dir "$RUN/work/game" --jobs 4
```
26 minutes with 11 jobs on the M4 Pro; one hour with 4 on an M4 with 16 GB, where it peaked at 4.4 GB. Yellow memory pressure is normal there; use `--jobs 2` only if swap keeps growing or the Mac turns slow. It can be stopped and started again: finished parts are reused. The result is about 1.7 GB. After it, `$RUN/work` can go.

## 9. The app
```bash
python3 aomretold-mac/tools/make_app.py --core macky-core --exe "$GAME/AoMRT_s.exe" --run "$RUN" --modules m4 --shaders "$RUN/shader_cache" --profile "$RUN/first-profile" --sign-in xbox-bridge/.build/release/XboxSignIn
open "aomretold-mac/build/Age of Mythology Retold.app"
```
The first start goes through the game's own welcome and its Code of Conduct: the player answers those. Then, in Options > Graphics, with 16 GB start at resolution scale 50 % and the lowest textures. New shaders are translated while playing, so the first minutes may stutter.

## 10. What to measure
A skirmish of 10 minutes against the AI: peak memory of `AoMRetold` and swap, `[perf] frames` with `MACKY_PERF_LOG=10`, `pmset -g therm`, and errors. With those settings the M4 Pro uses 7.2 GB in the menu. The log is `~/Library/Application Support/MackyGames/AoMRetold/last-session.log`: it may hold sign-in URLs, never paste it whole.

Known problem: about 2 in 20 starts closed right before the menu. Keep the lines with `threw` or `access violation` and open it again.
