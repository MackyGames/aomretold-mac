# Contributing

Thanks for helping. You do not need to be an expert, and English does not have to be perfect.

## How you can help

- **Players with the game on Steam and a Mac:** install the [latest release](https://github.com/MackyGames/aomretold-mac/releases) and tell us what worked and what did not.
- **Testers on other Macs:** we have only tested an M4 Pro with 24 GB on macOS 27.4. Reports from other Apple Silicon Macs, from macOS 26 and from long matches, full campaigns or multiplayer are the most valuable. Say the Mac model, memory, macOS version and the game's build.
- **Players who know the game well:** tell us what looks, sounds or behaves differently from Windows.
- **Programmers:** Direct3D 12, Metal, x64 translation and performance. Most of that work happens in [`macky-core`](https://github.com/MackyGames/macky-core); anything that serves more than this game lives there. See [docs/building.md](docs/building.md) to build, and [AGENTS.md](AGENTS.md) and [PLAN.md](PLAN.md) for the rules and the plan.

## Reporting a problem

Open an [issue](https://github.com/MackyGames/aomretold-mac/issues) with: your Mac, memory, macOS version, what you did, what you expected and what happened.

## Never send

- Game files, cracks or serial numbers.
- Modules or caches translated from the game.
- Logs with personal data. The game's log can hold sign-in addresses: never paste it whole, only the relevant lines with personal data removed.

## Code changes

1. Look through the open issues, or open one saying what you want to try.
2. Make a branch named `type/short-description` (for example `fix/window-focus`) and keep it to one thing.
3. Open a pull request against `main`. Say what you tested and on which Mac.
4. Write issues, code and pull requests in English.
5. Never test against your real game profile or Steam's `userdata`: use the checks in [docs/building.md](docs/building.md#rules-for-test-runs).

By contributing you agree that your code is released under the repository's [MIT license](LICENSE). The game, its files and trademarks are not ours and are not covered by it.
