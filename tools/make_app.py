#!/usr/bin/env python3
"""Build a local "Age of Mythology Retold.app" around macky-core's x64 host, with the game's own icon.

    make_app.py --core <macky-core checkout, built> --exe <AoMRT_s.exe> --run <folder> --profile <folder> [--modules b] [--sign-in <XboxSignIn>] [--out build]

--run holds the translated modules (native/aom-snap-<modules>.dylib and dlls-<modules>, built with the same macky-core); --profile is copied, once, as the app's own
profile in ~/Library/Application Support/MackyGames/AoMRetold, so the app never writes to the player's Windows folders.
The app is for this Mac only: it holds the game's artwork and paths of this machine, and stays out of git.
"""
import argparse
import json
import plistlib
import shutil
import subprocess
from pathlib import Path

from PIL import Image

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
export MACKY_X64_AOM_D3D12=1 MACKY_X64_AOM_WINDOW=1 MACKY_X64_AOM_STEPS=1500000000000 MACKY_MSGBOX=ok
if [[ -x "$here/XboxSignIn" ]]; then # the window the game asks for to sign in, and the session it keeps (never in the profile: it is copied for tests)
    export MACKY_X64_CHILD_PROGRAMS="TestWebClient.exe=$here/XboxSignIn;WebClient.exe=$here/XboxSignIn"
    export MACKY_X64_CREDENTIALS="$state/account/credentials.bin"
fi
export MACKY_DEV_CONSOLE="${{MACKY_DEV_CONSOLE:-1}}" SteamAppId=1934680
exec "$here/AoMRetold" aom >"$state/last-session.log" 2>&1
"""


def build_icon(exe, work, resources):
    """The icon of the exe, whole and unretouched, on a background of its own dark tone."""
    tools = Path(__file__).parent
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
    a = p.parse_args()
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
    launcher.write_text(LAUNCHER.format(exe=quote(a.exe), run=quote(run), modules=a.modules,
                                        shaders=quote((a.shaders or run / "shader_cache").resolve())))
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

    state = Path.home() / "Library/Application Support/MackyGames/AoMRetold"
    if not (state / "profile").exists():
        state.mkdir(parents=True, exist_ok=True)
        shutil.copytree(a.profile, state / "profile", symlinks=True)
    print(app)


if __name__ == "__main__":
    main()
