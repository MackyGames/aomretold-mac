# LAN play without internet

Study of 2026-12-26 for *Age of Mythology: Retold*, Steam, buildid 23996698. No code was written and the game was not opened: everything below comes from reading the executable, its data files, existing logs and public sources. What still needs a live test is marked **not verified**.

Requirement (Esteban): the resulting mod must work on Mac (`macky-core`), Windows and Linux.

## Short answer

- The original has no LAN mode a player can reach, and its LAN code still needs the lobby service. Playing without internet means running that service inside the house.
- **Recommendation:** one player hosts [ageServer](https://github.com/luskaner/ageServer) (formerly ageLANServer) as a separate, unmodified program. Windows and Linux join with its own launcher; our Mac port joins with a switch of ours, off by default.
- **One question decides the project:** does the game sign in to a local server while the real Steam client is in Offline Mode? ageServer's author says full offline play needs a Steam emulator ([README](https://github.com/luskaner/ageServer/blob/2779909b3c1b6c23c73bcfe002943037f6c0a306/README.md)). We do not use one, because it fakes the licence. If the answer is no, the honest version is "Steam online, match on the LAN".

## 1. What the game requires today

| Question | Answer | Evidence |
|---|---|---|
| Is there a LAN option? | No. No LAN text in the English string table, none in the extracted pregame screens. An internal command, `setRlinkMpMode` (0 online, 1 LAN), exists; no use of it was found in the readable game files (compressed files not covered). | Help text `0x144156575`, handler `0x140681b20`, flag `0x14544aa98` |
| Would that mode avoid the service? | No. It asks the lobby service for `/game/advertisement/getLanAdvertisements`, sending the ids heard on the network. | `0x14260b330`, `lanServerGuids` at `0x14260b46c` |
| When is Multiplayer enabled? | When two connection flags are set; another check can replace the second. Their exact meaning is inferred from the names on screen. | Getter `0x1406cefd0`; `MainMenu_PlayContentPage.xaml:184` |
| How does it detect a network? | It looks for a default route (destination 0.0.0.0), at most once per second. It does not test the internet there. | `0x140162040`, polled at `0x1402c1789` |
| Is Xbox sign-in required? | Not for the lobby service: existing logs show Xbox failing and the game then reaching `LoggedIn`. | `MythLog.txt`, our port and NotProton |
| Which server does it call? | `<environment>-api.worldsedgelink.com`, port 443. The default environment is `andromeda-live-release22`. A `defaultServer` setting can also be read; its source and precedence are unknown. | `0x1428fc2c0`, `0x1444ac9e0`, `0x1425ab680` |
| What does Windows do offline? | Its texts say playing online is only required on first launch, and that online services need Steam signed in and online. Players report that there is no offline LAN. | String table 16663, 16679; [Steam forum](https://steamcommunity.com/app/1934680/discussions/0/4334231305376393819) |

**Consequence of the route check:** a router with no internet should pass, because it still hands out a gateway. A direct cable or a switch alone would look offline unless a gateway is set by hand. Inferred from the code, not verified.

**Correction to our starting point:** lobby calls do not go through our WinHTTP shim. The exe carries its own libcurl 7.65.1 and OpenSSL (`0x1451db490`) and trusts the certificates in the game's `cacert.pem` (`0x1444ac4e0`). Only PlayFab and Xbox use WinHTTP.

## 2. `BattleServer.exe`

It is the relay: during a match, players send their orders to it and it passes them on. It does not create lobbies or sign anyone in.

- The game builds its command line at `0x1424b0e30`. Options include `-name`, `-bsPort`, `-webSocketPort`, `-outOfBandPort`, `-sslCert`, `-sslKey` and `-relayBroadcastPort`.
- It announces itself by UDP broadcast on port 9999 (`0x1426c1464`). Per ageServer, the packet is `21 24 00`, a 36-character id, the name length and name, and three ports ([source](https://github.com/luskaner/ageServer/blob/2779909b3c1b6c23c73bcfe002943037f6c0a306/common/battleServer/broadcast.go)). Its fallback ports are 27012, 27112 and 27212.
- The copy shipped with the game dates from 2021. ageServer calls it "a useless leftover" ([source](https://github.com/luskaner/ageServer/blob/2779909b3c1b6c23c73bcfe002943037f6c0a306/common/battleServer/resolver.go#L12)).

**Can `macky-core` run it?** Not today. `CreateProcess` only starts programs that have a native replacement (`x64_shims_win32_ops.cpp`, near line 307). It would need a second translated process, and we would still lack the lobby service. **A native relay is better**, and ageServer already includes one for the three systems.

## 3. What ageServer covers

Reviewed at commit `2779909`; latest release v2.0.2.

| Topic | Finding |
|---|---|
| Game support | *AoM: Retold*, **Steam only**. The Store version is [still open](https://github.com/luskaner/ageServer/issues/245). |
| Systems | The server runs on Windows, Linux and macOS 13 or later. The launcher covers Steam on Windows and Linux; on Mac it expects Wine or CrossOver for this game, not our port. |
| Replaces | The lobby service, the game's PlayFab service, part of `api`/`cdn.ageofempires.com`, and the relay. |
| Changes on each machine | Name redirection in the `hosts` file (administrator) and an extra certificate, in the system and in the game's `cacert.pem`. The launcher reverts them on exit. |
| Discovery | UDP 31978 and multicast 239.31.97.8. |
| Licence check | Off by default. `cached` forwards the player's sign-in to the official servers and, when they cannot be reached, accepts it for 30 days ([source](https://github.com/luskaner/ageServer/blob/2779909b3c1b6c23c73bcfe002943037f6c0a306/server/internal/routes/router/authMiddleware.go)). The host therefore handles each player's Steam ticket: play only with people you trust. |
| Its own licence | AGPL-3.0. We can run it as a separate program; we cannot copy its code into our MIT repos. |

**Use it as is.** Three limits:

- It ships catalogues captured from the official service. They must not enter our repos.
- Its data must follow each game update, so a new patch can break LAN play until it is updated.
- The relay's authors state it is not a clean-room work, so it is not a safe base for copying either.

**Inside our port, the system stays untouched.** The redirection fits in our name lookup (`x64_shims_ws2_32.cpp:404`), and the extra certificate can be added to what the game reads as `cacert.pem` and to our WinHTTP check. No `hosts` edit, no system certificate, no administrator, no game file changed.

## 4. Scenarios

Nothing here has been played yet. "Expected" is what the evidence supports.

| Match | Expected | Each player installs |
|---|---|---|
| Mac – Mac, both our port | Best first case: same build and same maths | Our port with the LAN switch on; one of them also runs ageServer |
| Mac – Windows | Possible once both compute exactly the same | Mac: our port. Windows: Steam game and ageServer launcher |
| Mac – Linux (Proton) | Same condition as Windows | Mac: our port. Linux: Steam game and ageServer launcher |
| Mac – NotProton | Same condition; useful to test with no PC | NotProton side: ageServer launcher, or manual `hosts` and certificate. Launcher support for NotProton not verified |
| Windows – Linux, no Mac | Already ageServer's own territory | ageServer launcher on both |

Every machine needs its own Steam account that owns the game, and the same game version.

**The condition for mixed matches:** each machine simulates the whole match, so any difference ends in "Out of sync". Our Game CRC (the fingerprint that must match) was `0x221724F9` against `0xF877F4BB` on NotProton. The fix is under way in the [online study](partidas-en-linea.md). LAN play does not avoid this problem.

## 5. Legal and fidelity limits

| Path | Decision |
|---|---|
| Steam emulator (Goldberg, gbe_fork) | **Discarded:** fakes the licence |
| Replacing the key inside the game (`AgeFakeSignKey.dll`) | **Discarded:** touches the protection. Not needed for a stock client |
| Injected DLLs in general | **Discarded:** they load through that emulator |
| Faking an Xbox session | **Discarded**, and not needed according to the logs |
| Local server with no licence check | **Esteban's decision.** Proposed: `cached`, so every player proves ownership online at least every 30 days |
| Local replacement of the official service | **Esteban's decision.** Not in the original, so it is an optional mod, off by default. ageServer gives no guarantee against bans |
| Bundling ageServer in our download | **Esteban's decision.** Proposed: no; link to its release page |

The local server grants content and progress that are not real. The LAN mode must use a separate profile and never write to Steam Cloud.

## 6. Recommendation

**ageServer as the shared server, plus a small connector of ours for the Mac.** It is the only path that serves the three systems without writing and maintaining a whole lobby service, and it needs no change to the game's protection.

Size: S = up to a few hundred lines, M = several hundred.

| # | Step | Where | Size |
|---|---|---|---|
| 0 | **Gate:** on Windows or NotProton, with stock ageServer and real Steam: (a) all online, (b) internet cut after sign-in, (c) Steam in Offline Mode from the start | Test only | S |
| 1 | Finish the Game CRC and maths match | `macky-core`, in progress | — |
| 2 | Per-process name redirection and extra certificate, generic and off by default | `macky-core` | S–M |
| 3 | AoM domain list, separate profile, no Steam Cloud | `aomretold-mac` | S |
| 4 | "LAN match" option: find a server (UDP 31978) or enter its address, with clear errors | `aomretold-mac` | M |
| 5 | Player guide for Mac, Windows and Linux, with the supported ageServer version | `aomretold-mac` | S |

How to read step 0:

- **(c) works:** full LAN play with no internet.
- **Only (b) works:** connect briefly, for example through a phone, then play with no internet.
- **Only (a) works:** the match stays on the LAN but Steam needs internet. Esteban decides whether that is worth building.

Steps 2–5 start only after step 0. Writing our own server is a later option, only if ageServer stops being maintained.

### How it is tested

1. One Mac with the server on the same machine: sign in, open the lobby browser, create a room.
2. Mac – Mac, then Mac – NotProton, Mac – Windows and Mac – Linux.
3. Each pair plays at least 15 minutes with combat, with no "Out of sync" and the same Game CRC in both `MythLog.txt` files.
4. Repeat with the router disconnected from the internet, in the mode step 0 allowed.
5. With the switch off, confirm the game talks to the official servers as before.
6. After each run, `cloud_log.txt` shows no upload for AppID 1934680.

## Not verified

- Steam tickets and sign-in in Offline Mode. Valve's [documentation](https://partner.steamgames.com/doc/api/ISteamUser) says real-time services are off without a connection, but not what happens to tickets.
- That buildid 23996698 works with ageServer v2.0.2. The environment name matches its supported range.
- How the original behaves offline on a real Windows PC. No log of an offline start exists.
- The `cached` mode with this game: read in its code, never run.
