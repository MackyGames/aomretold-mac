# Age of Mythology: Retold for Mac

Native port of *Age of Mythology: Retold* (Steam, x64, Direct3D 12) for Macs with Apple Silicon, without Wine or Rosetta, built on [`macky-core`](https://github.com/MackyGames/macky-core). It runs with your own legal copy of the game.

## Status

Phase 0 done ([docs/analisis.md](docs/analisis.md)); no game code yet. Plan in [PLAN.md](PLAN.md).

## What you need

- Your legal copy of *Age of Mythology: Retold*.
- A Mac with Apple Silicon and macOS 26 or later.

## Build and run

Steps in [AGENTS.md](AGENTS.md#how-to-run-it).

## How it is built

Rules and findings in [AGENTS.md](AGENTS.md). CPU translation, Win32 and DirectX on Metal live in `macky-core`.

## License

The code in this repository is released under the [MIT license](LICENSE), © Lovozeto - Esteban Loboguerrero.

- *Age of Mythology: Retold*, its files and its trademarks belong to their owners: they are not included here, and you need a legal copy to play.
- MackyGames is a trademark of Lovozeto - Esteban Loboguerrero. The MIT license covers the code, not the name or the mark.
