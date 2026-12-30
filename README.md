# Age of Mythology: Retold for Mac

A native port of *Age of Mythology: Retold* (Steam, x64, Direct3D 12) for Macs with Apple Silicon, **without Wine or Rosetta**. It is built on [`macky-core`](https://github.com/MackyGames/macky-core), which runs the game's own Windows executable and translates its code and graphics for your Mac.

![The native macOS launcher preparing the game for your Mac](docs/screenshots/launcher-preparing.png)

*The native macOS launcher preparing the game for your Mac.*

> **Beta pre-release (v0.1.0-beta.1).**
>
> - This is an **early test version** (signed for macOS). Expect rough edges while we finish testing on more Macs.
> - This is an **independent, open source project**. It is **not affiliated with** Microsoft, World's Edge, Forgotten Empires, Valve or Apple.
> - You **must own a legal copy of the game** on Steam. **Nothing from the game is included**: the app prepares your own copy on your own Mac.

## Status and tested hardware

**Tested on:** a MacBook Pro with Apple M4 Pro (24 GB memory), macOS 27.4, with the Steam copy. The app prepared the game from scratch in about 41 minutes on that Mac. A skirmish against the AI, the first campaign mission, the menu and the sound were checked.

**Not yet tested on:** other Apple Silicon Macs, macOS 26 (the minimum we target), long matches, full campaigns or live multiplayer.

| Edition | Status |
|---|---|
| Steam | Works in this pre-release |
| Microsoft Store / Xbox Game Pass | Planned, not supported yet |

| Part | Today |
|---|---|
| Menu, sound and graphics | Work |
| Skirmish against the AI | Playable. Large battles are slower: about 14 frames per second in the game's own benchmark, on an M4 Pro |
| Campaign | Only the start has been checked |
| Microsoft sign-in and online matches | Built, not yet tried with a real account |

## What you need

- A Mac with **Apple Silicon** and **macOS 26.0 or later**. With 16 GB of memory, start with low textures and 50 % resolution scale.
- **Your own legal copy of *Age of Mythology: Retold* on Steam**, installed with its Windows files, with Steam open and signed in to the account that owns it.
- **Apple's [Metal Shader Converter](https://developer.apple.com/metal/shader-converter/)**. The app does not carry it; without it the graphics step stops and says so.
- **Apple's Command Line Tools.** The app asks for them through Apple's own installer if they are missing.
- About 8 GB free besides the game, and time: preparing the game takes from half an hour to more than an hour, depending on the Mac.

## Getting started

1. Download the `.dmg` from [Releases](https://github.com/MackyGames/aomretold-mac/releases) and drag the app to Applications.
2. Open it normally.

The app finds the copy Steam installed, says what is missing and prepares the game; no Terminal and no commands. Everything made from the game stays on your Mac. It holds code translated from the game, so **do not share or publish it**.

More detail: [docs/build-on-another-mac.md](docs/build-on-another-mac.md).

## Known issues

- About 2 in 20 starts close right before the menu. Opening the app again works.
- Large battles run at about 14 frames per second on an M4 Pro. The game's benchmark scores 10, and the game says that blocks **ranked** matches.
- Shutting down the game takes about 40 seconds and shows an "ignores the close request" dialog.
- The game may show an "Unknown GPU Vendor" warning. It reports the real Apple GPU; we do not fake another brand.
- The Microsoft sign-in and online matches are untested with a real account; the game's music can stop after you leave the window (the same bug exists on Windows).
- The full list and the current work are in [AGENTS.md](AGENTS.md) and the [open issues](https://github.com/MackyGames/aomretold-mac/issues).

The game's log (`~/Library/Logs/MackyGames/Age of Mythology Retold.log`) can hold sign-in addresses: never paste it whole.

## Build it, contribute, learn more

- [docs/building.md](docs/building.md): build the app from source.
- [CONTRIBUTING.md](CONTRIBUTING.md): how players, testers and programmers can help.
- [AGENTS.md](AGENTS.md): rules, findings and detailed status.
- [PLAN.md](PLAN.md): the plan. [docs/analisis.md](docs/analisis.md): the study of the game.
- Optional mods live in a separate repository, `macky-mods`.

## About MackyGames

**Macky** (MackyGames) is an open source project to play classic PC games on Macs with Apple Silicon. The shared part is [`macky-core`](https://github.com/MackyGames/macky-core); each game has its own repository on top of it. It is made by Lovozeto (Esteban Loboguerrero). We are not engineers: we build it with the help of AI tools (Claude and Antigravity) and check results by running the tests and the games.

| | |
|---|---|
| Game | *Age of Mythology: Retold* (2024), PC version |
| Developers | World's Edge, Forgotten Empires, Tantalus Media, CaptureAge and Virtuos Games |
| Publisher | Xbox Game Studios |
| Rights holder | Microsoft |

## Acknowledgments

Thank you to the open-source projects we study as technical references — especially [DXMT](https://github.com/3Shain/dxmt), [vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton), [Wine](https://gitlab.winehq.org/wine/wine), [Proton](https://github.com/ValveSoftware/Proton), [NotProton](https://github.com/NotProtonNot/NotProton), [x86recomp](https://github.com/JTM-rootstorm/x86recomp), [daisy](https://github.com/nullmoth/daisy), and NX2Apple. We never copy code from them; we study their mechanisms and reimplement what we need in [`macky-core`](https://github.com/MackyGames/macky-core#acknowledgments), where the full list of reference projects lives.

## Not affiliated with anyone

This is an independent, open source project. It is **not affiliated with, endorsed by or sponsored by** any of the companies named here.

- Microsoft, World's Edge, Forgotten Empires, *Age of Mythology* and the *Age of Mythology* logo are trademarks of the Microsoft group of companies.
- Windows, DirectX, Direct3D and Xbox are trademarks of Microsoft. Steam is a trademark of Valve Corporation. Apple, Mac, macOS and Metal are trademarks of Apple Inc.
- Any other name belongs to its owner. We use names only to say what the project works with.

## License

The code in this repository is released under the [MIT license](LICENSE), © Lovozeto - Esteban Loboguerrero. The license covers our code only.

- The game is not included, and you need a legal copy to play.
- Games, their files and their trademarks belong to their owners.
- The game logo and art visible in the screenshots and in `resources/` belong to Microsoft / World's Edge (the logo in `resources/` comes from SteamGridDB) and are **outside the MIT license**.
- MackyGames is a trademark of Lovozeto - Esteban Loboguerrero. The MIT license does not cover the name or the mark.
