# Online matches

What an online match needs, what kept ours from working, and what only a live match can prove. Addresses are of buildid `26901076`, version 100.19.18883.0 (608707).

## `BattleServer.exe`: LAN only

The game launches it at startup (`0x1424aed10` → `0x1424b0e30`, `-serverLog -muninLog -simulationPeriod 50`) and does not react when it is missing. It is RelicLink's relay for matches on the local network (`-relayBroadcastPort`, `getLanAdvertisements`; `setRlinkMpMode` picks "online (0) or LAN (1)"). An internet match uses a relay of the service, whose address comes in the match data (`relayIP`, `relayRegion`). It is not needed to play online. LAN matches are not covered.

## Why "Browse Games" said "No Games Found"

The service only returns matches whose creator has the same `appBinaryChecksum`, `dataChecksum`, `modDLLChecksum`, mod name and version, and answers an empty list otherwise. (Seen in the independent server [ageLANServer](https://github.com/luskaner/ageLANServer), `findAdvertisements.go`; the real service is not open.)

`MythLog.txt` logs them as "Game CRC", "Data CRC" and "Mod CRC". Against the same version under NotProton on the same Mac:

| | Ours | NotProton |
|---|---|---|
| Game CRC | `0x221724F9` | `0xF877F4BB` |
| Data CRC | `0xF8FF521C` | `0xF8FF521C` |
| Mod CRC | 0 | 0 |

Game CRC (`0x1402ce740`) is the XOR of the CRC32 of the build number, the constant 4, the rule files in `Data.bar`, `game.cfg`, `production.cfg` and the random maps listed in `resources.xml` (`0x1401bebf0`). Recomputed outside the game, ours is exactly that sum without the 40 files of the 20 DLC maps, which are encrypted with AES (`0x1405bc530`). The game makes their key from a 64-byte secret, and our `BCryptGenerateSymmetricKey` refused anything longer than 32 bytes, where Windows ignores the rest ([documented](https://learn.microsoft.com/en-us/windows/win32/api/bcrypt/nf-bcrypt-bcryptgeneratesymmetrickey)). It then keeps the key as an `OpaqueKeyBlob`, which we refused too. So those maps could not be opened either.

**Fixed and verified (2026-12-26, run 70):** the game now logs `0xF877F4BB`, the same as under NotProton. Seeing real matches in the list still needs Esteban's live test.

## Staying in step

Every machine runs the whole simulation and only the orders travel, so one different bit ends in "Out of sync".

- **Maths functions: a real cause.** With 2 million arguments per function, macOS' `libm` and the game's `ucrtbase.dll` (10.0.18362.815) differ in the last bit of `sinf` 4.9 %, `cosf` 0.9 %, `powf` 0.6 %, `atan2f` 2.3 %, `tan` 38 %, `pow` 0.3 %. `sqrt`, `floor`, `ceil`, `fmod` and `_hypotf` do not. Players of Age of Empires II: DE under Proton report the same "out of sync" and fix it with Microsoft's DLL ([Proton issue 3189](https://github.com/ValveSoftware/Proton/issues/3189)). The port runs those functions from the game's own DLL (`macky-core`, `x64_guest_math`).
- **Rounding and denormals: no difference expected.** SSE and AVX arithmetic is IEEE 754 on both and `x64_certify` compares it with an x86-64 CPU. The game changes the floating point control word only to mask exceptions (the 25 calls to `_control87`, mask `0x8001F`).
- **Not known:** whether Windows 10 and 11 give the same bits as the DLL in the game's folder (Windows uses its own copy). Players of both meet every day, which suggests that they do.

## To check in a live match (Esteban)

1. Multiplayer > Browse Games > Reset Filters: the list must show matches.
2. Join a casual match, not ranked, and play 15 minutes or more with combat. No "Out of sync" message.
3. Host one and have somebody on Windows join.
