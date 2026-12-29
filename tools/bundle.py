#!/usr/bin/env python3
"""Put together "Age of Mythology Retold.app" from a finished build (the `aom_app` target of CMakeLists.txt calls it).

Nothing of the game goes in but its logo (resources/README.md): the app finds the player's copy and prepares it on their Mac (tools/launcher_helper.mm).
Metal Shader Converter is not carried either; Apple's licence question is open (macky-core#151).
"""
import argparse
import os
import plistlib
import shutil
import subprocess
from pathlib import Path

NAME = "Age of Mythology Retold"
REPO = Path(__file__).resolve().parent.parent


def run(*command):
    subprocess.run([str(c) for c in command], check=True, capture_output=True)


def carry_libraries(binaries, frameworks, dxc):
    """Copies the libraries macOS does not have next to the app and points the binaries at them."""
    frameworks.mkdir(exist_ok=True)

    def put(library, name):  # Homebrew's are read-only: a second build could not write over them
        (frameworks / name).unlink(missing_ok=True)
        shutil.copy(library.resolve(), frameworks / name)

    for binary in binaries:
        for line in subprocess.run(["otool", "-L", binary], check=True, capture_output=True, text=True).stdout.splitlines()[1:]:
            name = line.split(" (")[0].strip()
            if name.startswith(("/usr/lib/", "/System/")) or "metalirconverter" in name:
                continue
            source = Path(name.replace("@rpath", "/usr/local/lib"))
            put(source, source.name)
            run("install_name_tool", "-change", name, f"@executable_path/../Frameworks/{source.name}", binary)
            if source.name.startswith("libSDL2"):  # sdl2-compat opens SDL 3 by itself, next to it
                put(Path("/opt/homebrew/opt/sdl3/lib/libSDL3.0.dylib"), "libSDL3.dylib")
                put(Path("/opt/homebrew/opt/sdl3/lib/libSDL3.0.dylib"), "libSDL3.0.dylib")
    put(dxc, "libdxcompiler.dylib")
    for lib in frameworks.glob("*.dylib"):
        lib.chmod(0o755)
        run("install_name_tool", "-id", f"@rpath/{lib.name}", lib)
        run("codesign", "--force", "--sign", "-", lib)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("build", "core", "dxc", "sign-in"):
        p.add_argument("--" + name, type=Path, required=True)
    p.add_argument("--icon-exe", default="", help="the game's exe, for its icon: that app is for this Mac only")
    a = p.parse_args()
    if not a.dxc.exists():
        p.error(f"missing {a.dxc}: docs/build-on-another-mac.md, DirectX Shader Compiler")

    contents = a.build / f"{NAME}.app/Contents"
    macos, helpers, resources, frameworks = (contents / d for d in ("MacOS", "Helpers", "Resources", "Frameworks"))
    for folder in (macos, helpers, resources / "locale/macky"):
        folder.mkdir(parents=True, exist_ok=True)
    binaries = []
    for source, to in ((a.build / "AoMLauncher", macos), (a.build / "AoMRetold", macos), (a.build / "aom_launcher_helper", helpers),
                       (a.build / "macky_core/macky_recomp", helpers)):
        binaries.append(to / source.name)
        temporary = to / (source.name + ".new")  # never write over a program that may be running
        shutil.copy2(source, temporary)
        os.replace(temporary, binaries[-1])
    carry_libraries(binaries[1:], frameworks, a.dxc)
    if a.sign_in.exists():
        shutil.copy2(a.sign_in, macos / "XboxSignIn")
    else:
        print(f"warning: no {a.sign_in}: this app cannot sign in to Xbox")
    shutil.copy2(a.build / "macky_core/macky_basic.metallib", resources)
    for data in ("exe_sha256.txt", "pso_list_d3d12.tsv"):
        shutil.copy2(REPO / "data" / data, resources)
    shutil.copy2(REPO / "resources/logo.png", resources)
    for table in (a.core / "locale").glob("*.strings"):
        shutil.copy2(table, resources / "locale/macky")
    (contents / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleDisplayName": NAME, "CFBundleName": NAME, "CFBundleExecutable": "AoMLauncher",
        "CFBundleIdentifier": "com.mackygames.aomretold", "CFBundlePackageType": "APPL",
        "CFBundleIconFile": "AppIcon", "CFBundleIconName": "AppIcon", "CFBundleInfoDictionaryVersion": "6.0",
        "LSMinimumSystemVersion": "26.0",
        "LSApplicationCategoryType": "public.app-category.strategy-games", "LSSupportsGameMode": True,
        "NSHighResolutionCapable": True, "MackyHelper": "aom_launcher_helper",
        # They load the module made on the player's Mac, or Metal Shader Converter, which has no developer (macky release).
        "MackyLocalCode": ["AoMRetold", "aom_launcher_helper", "macky_recomp"],
        "NSRemovableVolumesUsageDescription": "The game is played from the disk where Steam installed it."}))
    # The version (version.txt) and where the app looks for a newer one (resources/update.cfg).
    run("cmake", f"-DPLIST={contents / 'Info.plist'}", f"-DGAME={REPO}", "-P", a.core / "cmake/app_version.cmake")
    if a.icon_exe:
        from make_app import build_icon
        work = a.build / "appicon"
        work.mkdir(exist_ok=True)
        build_icon(Path(a.icon_exe), work, resources)
    for binary in [*binaries[1:], macos / "XboxSignIn"]:
        if binary.exists():
            run("codesign", "--force", "--sign", "-", binary)
    run("codesign", "--force", "--sign", "-", contents.parent)
    print(contents.parent)


if __name__ == "__main__":
    main()
