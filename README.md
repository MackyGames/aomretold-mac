# Age of Mythology: Retold for Mac

A project to play the Windows version of *Age of Mythology: Retold* on Macs with Apple Silicon, without Wine or Rosetta.

> **Not ready for players yet.** This is not an official product: we are not affiliated with Microsoft, World's Edge, Valve or Apple. The game is not included. [Details](#not-affiliated-with-anyone).

## What Macky is and where it comes from

**Macky** (MackyGames) is an open source project to play classic PC games on Macs with Apple Silicon, without Wine or Rosetta. The shared part is [`macky-core`](https://github.com/MackyGames/macky-core); each game has its own repository on top of it.

MackyGames is made by Lovozeto (Esteban Loboguerrero), who wanted to play these games on a Mac. We are not engineers. We build it with the help of two AI tools, Claude and Antigravity, and we check the results by running the tests and the games. If you know more than we do about any of this, [we would love your help](#we-are-looking-for-help).

## Which game this is for, and who owns it

| | |
|---|---|
| Game | *Age of Mythology: Retold* (2024), PC version |
| Developers | World's Edge, Forgotten Empires, Tantalus Media, CaptureAge and Virtuos Games |
| Publisher | Xbox Game Studios |
| Rights holder | Microsoft |

This repository has the tools and studies that run the game on a Mac, not the game.

## Status

In development, tested with the Steam edition:

| Part | Today |
|---|---|
| Menu, sound and graphics | Work |
| Skirmish against the AI | Playable. Large battles are slow: about 14 frames per second in the game's own benchmark, on an M4 Pro |
| Campaign | Only the start has been checked |
| Microsoft sign-in and online matches | Built, not yet tried with a real account |
| Microsoft Store and Game Pass edition | Planned |

Known problem: about 2 in 20 starts close right before the menu. Opening it again works.

## What you need

- A Mac with Apple Silicon and macOS 26 or later. With 16 GB of memory, use low textures and 50 % resolution scale.
- Your own legal copy of the game on Steam, with its Windows files on a disk.
- Steam for Mac open, signed in with the account that owns the game.
- About 15 GB free, besides the game.
- Some experience with the Terminal, and time: translating the game takes from half an hour to more than an hour.

## Build and run

There is no download. You build the app on your Mac from your own copy, following **[Build and run on another Mac](docs/build-on-another-mac.md)** step by step: what to install, the commands and what each one should say.

The app you build contains code translated from the game. It is only for you: **do not share or publish it.**

## We are looking for help

You do not need to be an expert. This is what helps most:

- **People with the game on Steam and a Mac:** follow the guide and tell us where it failed, on which Mac and with how much memory.
- **Players who know the game well:** tell us what looks or behaves differently from Windows.
- **Programmers:** Direct3D 12, Metal, x64 translation and performance. Most of that work happens in `macky-core`.

**How to start**

1. Look through the [open issues](https://github.com/MackyGames/aomretold-mac/issues), or open a new one and tell us what you found or what you want to try.
2. For a change, make a branch named `type/short-description` (for example `fix/window-focus`), keep it to one thing and open a pull request. Say what you tested and on which Mac.
3. Write issues, code and pull requests in English. It does not have to be perfect.

**Never send** game files, cracks, serial numbers, modules translated from a game, or logs with personal data.

The game's log can hold sign-in addresses: never paste it whole.

## Learn more

- [AGENTS.md](AGENTS.md): rules, findings and detailed status.
- [PLAN.md](PLAN.md): the plan. [docs/analisis.md](docs/analisis.md): the study of the game.
- Optional mods live in a separate repository, `macky-mods`.

## Not affiliated with anyone

This is an independent, open source project. It is **not affiliated with, endorsed by or sponsored by** any of the companies named here.

- Microsoft, World's Edge, *Age of Mythology* and the *Age of Mythology* logo are trademarks of the Microsoft group of companies.
- Windows, DirectX, Direct3D and Xbox are trademarks of Microsoft. Steam is a trademark of Valve Corporation. Apple, Mac, macOS and Metal are trademarks of Apple Inc.
- The logo in `resources/` says which game the app opens. It comes from SteamGridDB, belongs to its owner and is not under this repository's license.
- Any other name belongs to its owner. We use names only to say what the project works with.

## License

The code in this repository is released under the [MIT license](LICENSE), © Lovozeto - Esteban Loboguerrero. The license covers our code only.

- The game is not included, and you need a legal copy to play.
- Games, their files and their trademarks belong to their owners.
- MackyGames is a trademark of Lovozeto - Esteban Loboguerrero. The MIT license does not cover the name or the mark.
