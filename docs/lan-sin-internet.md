# LAN play without internet

Study of 2026-12-26 for *Age of Mythology: Retold*, Steam, buildid 23996698. No code was written and the game was not opened: everything below comes from reading the executable, its data files, existing logs and public sources. What still needs a live test is marked **not verified**.

Requirement (Esteban): the resulting mod must work on Mac (`macky-core`), Windows and Linux.

## Short answer

- The original has no LAN mode a player can reach, and its leftover LAN code still needs the online lobby service.
- **Recommendation (Esteban's idea, 2026-12-26):** our own "LAN Multiplayer" button in the Play menu, with direct play between machines. It skips the online lobby, so no Steam ticket, Xbox session or replacement server is involved. Each player still opens the game with their real Steam copy.
- **Why it looks possible:** the match sends its traffic through one replaceable part (section 6). We would write another version of it for the local network. The room still has other ties to the online library that must be mapped first.
- **Main unknown:** whether the game on Windows and Linux accepts our library. If its protection rejects it, we do not bypass it; [ageServer](https://github.com/luskaner/ageServer) is plan B there.

This replaces the first version of this study, which recommended ageServer as the main path.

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

**If plan B is needed, use it as is.** Three limits:

- It ships catalogues captured from the official service. They must not enter our repos.
- Its data must follow each game update, so a new patch can break LAN play until it is updated.
- The relay's authors state it is not a clean-room work, so it is not a safe base for copying either.

**Inside our port, the system stays untouched.** The redirection fits in our name lookup (`x64_shims_ws2_32.cpp:404`), and the extra certificate can be added to what the game reads as `cacert.pem` and to our WinHTTP check. No `hosts` edit, no system certificate, no administrator, no game file changed.

## 4. Scenarios

The "installs" column describes plan B (ageServer). With our own LAN mode, every player installs the same mod: built into our port on Mac, a library beside the game on Windows and Linux.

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
| ageServer's companion DLLs | **Discarded:** they load through that emulator |
| Our own library inside the game (Windows, Linux) | Acceptable only if the game starts normally with it. If the protection rejects it, we stop; no bypass |
| Faking an Xbox session | **Discarded**, and not needed according to the logs |
| Plan B: local server with no licence check | **Esteban's decision.** Proposed: `cached`, so every player proves ownership online at least every 30 days |
| Plan B: local replacement of the official service | **Esteban's decision.** Not in the original, so it is an optional mod, off by default. ageServer gives no guarantee against bans |
| Plan B: bundling ageServer in our download | **Esteban's decision.** Proposed: no; link to its release page |

The plan B server grants content and progress that are not real. Either LAN mode must use a separate profile and never write to Steam Cloud.

## 6. Recommendation: our own LAN mode

### Why it fits the game

- The match (`BMPGame`) holds one session object at offset `0xC0` and calls it to host (`+0x20`, from `0x1424b9310`) and to join (`+0x28`, from `0x1424b9550`).
- That object follows an abstract interface (`0x144838eb0`): 29 of its 45 functions are empty and must be supplied. The game supplies them with `BSessionRelicLink` (`0x144838aa0`). It is created and stored in one place, `0x140398260`.
- A LAN version supplies the same functions over our own connection. The match, the turn system and the rules stay the game's own.
- The code also has an "offline hosting" branch (`0x142618752`), consistent with skirmish working without the service.

**It is not the only tie to RelicLink.** Hosting and joining also call the global object at `0x14544a668` first (`0x1424b9353`, `0x1424b9583`), and the room code around them uses it more (`0x1424c7f00`). The first map is in [lan-mapa-sesion.md](lan-mapa-sesion.md): 8 of the 29 functions do real work, and the match code calls the online library directly in about 33 places.

### The button

Esteban's decision: above **Load**, in the same style.

- Load is a `PanelButton` with the `ButtonPanelSmall` style, in the stack at `MainMenu_PlayContentPage.xaml:244-267`. Ours goes before line 245 with that style. Label: "LAN MULTIPLAYER" / "MULTIJUGADOR LAN".
- It must not depend on `IsMultiplayerAvailable`, so it stays enabled without internet.
- Load, Continue and Replays move down one place. In Esteban's screenshot (1899x980) the column would end about 10 px above the chat box, so smaller windows need checking.
- Longshot shows the same pattern: `pauseMenu.addButton()` adds an entry that looks like the game's own (`docs/modding/pause-menu.md`). It is GPL, so we take the idea and not the code.
- How the click reaches our code, and how the changed screen is loaded without editing the game's files, are not verified.

### The flow

1. LAN Multiplayer → **Create match** or **Join match**.
2. Join lists the matches found on the network, with the option to type an address.
3. The host uses the game's own match setup; players choose god, team and colour.
4. Before starting, both sides compare game version and Game CRC. If they differ, the message says what differs instead of failing mid-match.

### Steps

Size: S = up to a few hundred lines, M = several hundred, L = more than a thousand.

| # | Step | Where | Size |
|---|---|---|---|
| 0 | Document the session interface ([first map done](lan-mapa-sesion.md)) and the direct calls to the online library | `aomretold-mac` docs | M |
| 1 | **Gate:** on Windows and Proton, does the game start with a harmless library of ours loaded? If the protection rejects it, stop there | Test only | S |
| 2 | Finish the Game CRC and maths match | `macky-core`, in progress | — |
| 3 | LAN session: discovery, connection, ordered delivery, disconnection. Portable C++, shared by the three systems | `aomretold-mac` | L |
| 4 | Connect it on Mac, with a generic way to add guest-callable objects and replace a screen file | `macky-core` + `aomretold-mac` | M |
| 5 | Button and create/join screens | `aomretold-mac` | M |
| 6 | Windows and Linux library, the same one under Proton | `aomretold-mac` | M |

Mac – Mac comes first because it does not depend on the gate. The addresses belong to buildid 23996698: each game update needs them found again, and the mod must switch itself off on an unknown version.

### Limits

- The real licence check at startup stays. Starting with Steam in Offline Mode is expected to work, as for single player; not verified.
- No protection code is changed or bypassed.
- No achievements, ranking or progress from LAN matches, and no writes to Steam Cloud.
- It is an optional mod: with it off, the menu and the online game are the original's.

### How it is tested

1. Two copies on one Mac, or two Macs: find, join, start.
2. Mac – Mac, then Mac – NotProton, Mac – Windows and Mac – Linux: at least 15 minutes with combat, no "Out of sync".
3. Repeat with no internet and Steam in Offline Mode.
4. Unplug one player mid-match: the other gets a clear message.
5. With the mod off, the menu and online play are unchanged. `cloud_log.txt` shows no upload for AppID 1934680.

## Not verified

- Whether the protection accepts a library or a replaced session object on Windows and Proton.
- For plan B: Steam tickets and sign-in in Offline Mode. Valve's [documentation](https://partner.steamgames.com/doc/api/ISteamUser) says real-time services are off without a connection, but not what happens to tickets.
- That buildid 23996698 works with ageServer v2.0.2. The environment name matches its supported range.
- How the original behaves offline on a real Windows PC. No log of an offline start exists.
- The `cached` mode with this game: read in its code, never run.
