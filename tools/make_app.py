#!/usr/bin/env python3
"""Build a local "Age of Mythology Retold.app" around macky-core's x64 host, with the game's own icon.

    make_app.py --core <macky-core checkout, built> --exe <AoMRT_s.exe> --run <folder> --profile <folder> [--modules b] [--sign-in <XboxSignIn>] [--out build]

--run holds the translated modules (native/aom-snap-<modules>.dylib and dlls-<modules>, built with the same macky-core); --profile is copied, once, as the app's own
profile in ~/Library/Application Support/MackyGames/AoMRetold, so the app never writes to the player's Windows folders.
The app is for this Mac only: it holds the game's artwork and paths of this machine, and stays out of git.
--portable makes one for another Mac, whose player owns the game on Steam, with an Apple chip and the same macOS: it also carries modules translated from
the player's copy of the game, so it is never published.
"""
import argparse
import json
import plistlib
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw

NAME = "Age of Mythology Retold"

LAUNCHER = """#!/bin/zsh
# The menus include the development console (View). The log of the last session is kept next to the profile.
state="$HOME/Library/Application Support/MackyGames/AoMRetold"
here="${{0:A:h}}"
if [[ ! -e {exe} ]]; then
    osascript -e 'display alert "Age of Mythology: Retold" message "No encuentro el juego. Conecta el disco donde está instalado y vuelve a abrir la app."' >/dev/null
    exit 1
fi
export MACKY_AOM_EXE={exe}
export MACKY_X64_AOM_PROFILE="$state/profile"
export MACKY_X64_NATIVE={run}/native/aom-snap-{modules}.dylib MACKY_X64_DLL_MODULES={run}/dlls-{modules}
export MACKY_X64_SHADER_CACHE={shaders}
export MACKY_X64_AOM_D3D12=1 MACKY_X64_AOM_WINDOW=1 MACKY_X64_AOM_STEPS=1000000000000000000 MACKY_MSGBOX=ok
if [[ -x "$here/XboxSignIn" ]]; then # the window the game asks for to sign in, and the session it keeps (never in the profile: it is copied for tests)
    export MACKY_X64_CHILD_PROGRAMS="TestWebClient.exe=$here/XboxSignIn;WebClient.exe=$here/XboxSignIn"
    export MACKY_X64_CREDENTIALS="$state/account/credentials.bin"
fi
export MACKY_STEAM_INVITES=1 # invitations sent from a lobby reach the friend
export MACKY_DEV_CONSOLE="${{MACKY_DEV_CONSOLE:-1}}" SteamAppId=1934680
exec "$here/AoMRetold" aom >"$state/last-session.log" 2>&1
"""


# --portable: everything but the game travels inside the app. The game stays where Steam put it, on this Mac or on an external disk.
PORTABLE = """#!/bin/zsh
state="${MACKY_AOM_STATE:-$HOME/Library/Application Support/MackyGames/AoMRetold}"
here="${0:A:h}"
data="${here:h}/Resources/game-data"
say() { osascript -e "display alert \\"Age of Mythology: Retold\\" message \\"$1\\"" >/dev/null }
if (( $(sysctl -n hw.optional.arm64 2>/dev/null) != 1 )); then say "Este juego necesita un Mac con Apple Silicon."; exit 1; fi
games=(@EXE@ "$HOME/Library/Application Support/Steam/steamapps/common/Age of Mythology Retold/AoMRT_s.exe"
       /Volumes/*/SteamLibrary/steamapps/common/"Age of Mythology Retold"/AoMRT_s.exe(N))
for exe in $games; do [[ -r $exe ]] && break; exe=; done
if [[ -z $exe ]]; then say "No encuentro el juego. Conecta el disco donde está instalado y vuelve a abrir la app."; exit 1; fi
if ! pgrep -x steam_osx >/dev/null; then say "Abre Steam, inicia sesión con la cuenta que tiene el juego y vuelve a abrir la app."; exit 1; fi
if [[ ! -d "$state/profile" ]]; then mkdir -p "$state" && cp -R "$data/profile" "$state/profile" || exit 1; fi
export MACKY_AOM_EXE="$exe" MACKY_X64_AOM_PROFILE="$state/profile"
export MACKY_X64_NATIVE="$data/aom-snap.dylib" MACKY_X64_DLL_MODULES="$data/dlls" MACKY_X64_SHADER_CACHE="$data/shader_cache"
export MACKY_METALLIB="${here:h}/Resources/macky_basic.metallib" MACKY_DXC_LIB="${here:h}/Frameworks/libdxcompiler.dylib"
export MACKY_X64_AOM_D3D12=1 MACKY_X64_AOM_WINDOW=1 MACKY_X64_AOM_STEPS=1000000000000000000 MACKY_MSGBOX=ok
export MACKY_X64_CHILD_PROGRAMS="TestWebClient.exe=$here/XboxSignIn;WebClient.exe=$here/XboxSignIn"
export MACKY_X64_CREDENTIALS="$state/account/credentials.bin"
export MACKY_STEAM_INVITES=1 # invitations sent from a lobby reach the friend
export MACKY_PERF_LOG="${MACKY_PERF_LOG:-10}" MACKY_DEV_CONSOLE="${MACKY_DEV_CONSOLE:-1}" SteamAppId=1934680
exec "$here/AoMRetold" aom >"$state/last-session.log" 2>&1
"""


def bundle_libraries(binary, frameworks, dxc):
    """Copies the libraries that are not macOS's next to the app and points the binary at them."""
    frameworks.mkdir(exist_ok=True)
    listed = subprocess.run(["otool", "-L", binary], check=True, capture_output=True, text=True).stdout
    for line in listed.splitlines()[1:]:
        name = line.split(" (")[0].strip()
        if name.startswith(("/usr/lib/", "/System/")):
            continue
        source = Path(name.replace("@rpath", "/usr/local/lib"))
        shutil.copy(source.resolve(), frameworks / source.name)
        subprocess.run(["install_name_tool", "-change", name, f"@executable_path/../Frameworks/{source.name}", binary],
                       check=True, capture_output=True)
        if source.name.startswith("libSDL2"):  # sdl2-compat opens SDL 3 by itself, next to it
            shutil.copy(Path("/opt/homebrew/opt/sdl3/lib/libSDL3.0.dylib").resolve(), frameworks / "libSDL3.0.dylib")
            shutil.copy(frameworks / "libSDL3.0.dylib", frameworks / "libSDL3.dylib")
    shutil.copy(dxc.resolve(), frameworks / "libdxcompiler.dylib")
    for lib in frameworks.glob("*.dylib"):
        lib.chmod(0o755)
        subprocess.run(["install_name_tool", "-id", f"@rpath/{lib.name}", lib], check=True, capture_output=True)
        subprocess.run(["codesign", "--force", "--sign", "-", lib], check=True, capture_output=True)


def build_plain_icon(tools, exe, work, resources):
    """The same icon as an .icns, with what macOS brings: actool comes only with full Xcode."""
    subprocess.run(["python3", tools / "extract_icon.py", exe, work / "aom.ico", work / "aom.png"], check=True)
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    plate = Image.new("RGBA", (1024, 1024), (30, 25, 23, 255))
    mask = Image.new("L", (1024, 1024), 0)
    ImageDraw.Draw(mask).rounded_rectangle((100, 100, 924, 924), 185, fill=255)
    art = Image.open(work / "aom.png").convert("RGBA").resize((676, 676), Image.LANCZOS)
    plate.alpha_composite(art, (174, 174))
    canvas.paste(plate, (0, 0), mask)
    iconset = work / "AppIcon.iconset"
    iconset.mkdir(exist_ok=True)
    for size in (16, 32, 128, 256, 512):
        canvas.resize((size, size), Image.LANCZOS).save(iconset / f"icon_{size}x{size}.png")
        canvas.resize((2 * size, 2 * size), Image.LANCZOS).save(iconset / f"icon_{size}x{size}@2x.png")
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", resources / "AppIcon.icns"], check=True)


def build_icon(exe, work, resources):
    """The icon of the exe, whole and unretouched, on a background of its own dark tone."""
    tools = Path(__file__).parent
    if subprocess.run(["xcrun", "--find", "actool"], capture_output=True).returncode != 0:
        build_plain_icon(tools, exe, work, resources)
        return
    icon = work / "AppIcon.icon"
    (icon / "Assets").mkdir(parents=True, exist_ok=True)
    subprocess.run(["python3", tools / "extract_icon.py", exe, work / "aom.ico", work / "aom.png"], check=True)
    Image.open(work / "aom.png").convert("RGBA").resize((1024, 1024), Image.LANCZOS).save(icon / "Assets/zeus.png")
    layer = {"glass": False, "image-name": "zeus.png", "name": "zeus",
             "position": {"scale": 0.82, "translation-in-points": [0, 0]}}
    (icon / "icon.json").write_text(json.dumps({
        "fill": {"linear-gradient": ["srgb:0.17,0.14,0.13,1.0", "srgb:0.07,0.05,0.05,1.0"]},
        "groups": [{"layers": [layer], "shadow": {"kind": "neutral", "opacity": 0.5},
                    "translucency": {"enabled": False, "value": 0.5}}],
        "supported-platforms": {"squares": "shared"}}, indent=2))
    subprocess.run(["xcrun", "actool", icon, "--compile", resources, "--platform", "macosx",
                    "--minimum-deployment-target", "14.0", "--app-icon", "AppIcon", "--include-all-app-icons",
                    "--output-partial-info-plist", work / "partial.plist"], check=True, stdout=subprocess.DEVNULL)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("core", "exe", "run", "profile"):
        p.add_argument("--" + name, type=Path, required=True)
    p.add_argument("--shaders", type=Path, help="shader cache (default: <run>/shader_cache)")
    p.add_argument("--modules", default="b", help="name of the translated modules in --run")
    p.add_argument("--sign-in", type=Path, help="XboxSignIn, built in ../xbox-bridge with `swift build -c release`")
    p.add_argument("--out", type=Path, default=Path(__file__).parent.parent / "build")
    p.add_argument("--portable", action="store_true", help="an app for another Mac: modules, caches, libraries and graphics settings inside")
    p.add_argument("--dxc", type=Path, help="libdxcompiler.dylib, for --portable")
    a = p.parse_args()
    if a.portable and not (a.dxc and a.sign_in):
        p.error("--portable needs --dxc and --sign-in")
    core, run = a.core.resolve(), a.run.resolve()
    for needed in (run / f"native/aom-snap-{a.modules}.dylib", run / f"dlls-{a.modules}"):
        if not needed.exists():
            p.error(f"missing {needed}")

    app = a.out.resolve() / f"{NAME}.app"
    macos, resources = app / "Contents/MacOS", app / "Contents/Resources"
    macos.mkdir(parents=True, exist_ok=True)
    (resources / "locale/macky").mkdir(parents=True, exist_ok=True)
    shutil.copy2(core / "build/test_x64_hybrid", macos / "AoMRetold")
    shutil.copy2(core / "build/macky_basic.metallib", resources)
    if a.sign_in:
        shutil.copy2(a.sign_in, macos / "XboxSignIn")
    for table in (core / "locale").glob("*.strings"):
        shutil.copy2(table, resources / "locale/macky")
    quote = lambda path: "'" + str(path).replace("'", "'\\''") + "'"
    launcher = macos / "launch"
    shaders = (a.shaders or run / "shader_cache").resolve()
    if a.portable:
        launcher.write_text(PORTABLE.replace("@EXE@", quote(a.exe)))
        bundle_libraries(macos / "AoMRetold", app / "Contents/Frameworks", a.dxc)
        data = resources / "game-data"
        data.mkdir()
        shutil.copy2((run / f"native/aom-snap-{a.modules}.dylib").resolve(), data / "aom-snap.dylib")
        (data / "dlls").mkdir()
        for module in (run / f"dlls-{a.modules}").glob("*.dylib"):
            shutil.copy2(module, data / "dlls")
        shutil.copytree(shaders, data / "shader_cache")
        # Only the graphics settings: the rest of a profile is its player's (account id, options, agreements, caches, logs).
        settings = Path("Users/macky/Games/Age of Mythology Retold/temp/GraphicalProfile.xml")
        (data / "profile" / settings).parent.mkdir(parents=True)
        shutil.copy(a.profile / settings, data / "profile" / settings)
    else:
        launcher.write_text(LAUNCHER.format(exe=quote(a.exe), run=quote(run), modules=a.modules, shaders=quote(shaders)))
    launcher.chmod(0o755)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleDisplayName": NAME, "CFBundleName": NAME, "CFBundleExecutable": "launch",
        "CFBundleIdentifier": "com.mackygames.aomretold", "CFBundlePackageType": "APPL",
        "CFBundleIconFile": "AppIcon", "CFBundleIconName": "AppIcon", "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1", "LSMinimumSystemVersion": "26.0",
        "LSApplicationCategoryType": "public.app-category.strategy-games", "LSSupportsGameMode": True,
        "NSHighResolutionCapable": True}))
    work = a.out.resolve() / "appicon"
    work.mkdir(exist_ok=True)
    build_icon(a.exe, work, resources)
    subprocess.run(["codesign", "--force", "--deep", "--sign", "-", app], check=True)

    if a.portable:
        print(app)
        return
    state = Path.home() / "Library/Application Support/MackyGames/AoMRetold"
    if not (state / "profile").exists():
        state.mkdir(parents=True, exist_ok=True)
        shutil.copytree(a.profile, state / "profile", symlinks=True)
    print(app)


if __name__ == "__main__":
    main()
