# Map of the match session

Step 0 of [LAN play without internet](lan-sin-internet.md): what our own LAN mode must supply. Read from the executable of buildid 23996698 on 2026-12-26; nothing was run. Names in quotes come from the game's own texts. The other names are ours, inferred from the code, and "likely" marks the weaker ones.

## Result

- The match needs 29 functions from the session object. **Only 8 do real work**; 11 look something up and 10 are empty or return a fixed value.
- The room logic (settings, lock, start) already belongs to the match and travels as ordinary messages through this object. We do not need to rewrite it.
- The match code also calls the online library directly in about 33 places. These must be answered or avoided.
- **Still open:** how much of the rest of the game asks the online library something during a match.

## The 29 functions

Interface `0x144838eb0`, the game's version `0x144838aa0`. The offset is the position in the function table.

### Real work (8)

| Offset | Address | What it does |
|---|---|---|
| `+0x20` | `0x1424d3d70` | Host: prepares the session data and adds the local player |
| `+0x28` | `0x1424d35c0` | Join. Does nothing if we are the host |
| `+0x30` | `0x1424d3d50` | Returns success only on the host |
| `+0x38` | `0x1424d40a0` | Leave, with a reason code ("Leave") |
| `+0x40` | `0x1424d4e60` | Change the number of places; the host removes players above it |
| `+0x50` | `0x1424d4ee0` | Remove a player; host only |
| `+0x60` | `0x1424d51f0` | Set one flag on every player |
| `+0x68` | `0x1424d41d0` | Send a message |

### Lookups (11)

| Offset | What it returns |
|---|---|
| `+0x78`, `+0x80` | Player by number (`+0x78` jumps to `+0x80`) |
| `+0x88` | Does that player number exist? |
| `+0x90` | One flag of a player |
| `+0x98`, `+0xA8` | Likely the local player: number, then object |
| `+0xA0`, `+0xB0` | Likely the host: number, then object |
| `+0xB8` | Number of a given player |
| `+0xC0` | Number of players |
| `+0x100` | Are we the host? (compares two ids) |

### Empty or fixed (10)

`+0x48` returns 12, likely the maximum number of places. `+0xE0` returns true. `+0xC8`, `+0xD0`, `+0xD8`, `+0x118` and `+0x120` return 0. `+0x58`, `+0x108` and `+0x110` do nothing.

The game's version also replaces some functions that have a default, such as the regular update (`+0x70`, `0x1424d45c0`). We will need that one too.

## How messages travel

- While a match is in batch mode, small messages are packed together and sent at least 25 ms apart (`0x1424d4900`), in buffers of `0x4000` bytes (`0x1424d2a00`).
- The session receives messages and passes them to the match, which handles them at `0x1424bd030`.
- The match has its own messages for the room: "cRequestSettingsPacket", "lock settings", "cSyncChannelStartPacket", "start game" and "launch abort request".
- The turn channels (`Channel.cpp`) and the clock between players (`TimeSync.cpp`) sit above the session, so they stay the game's own.

## Direct calls to the online library

Its root object is `0x145ce63c0`. Counted by following each read of that object to its next call, so these are minimums.

| Code | Calls |
|---|---|
| Match (`mpgame.cpp`, `0x1424b88b0`–`0x1424c2000`) | 16 |
| Retold's own match layer (`AthensMPGame.cpp`, `0x1409cce00`–`0x1409d3a00`) | 17 |
| The game's session (`sessionRelicLink.cpp`) | 30; ours would not use them |
| Channels and clock | 2 in the channel range, 0 in the clock |

Across the whole executable, 1,862 functions read that object. Most of the ones sampled are menus and social features, but how many run during a match is not measured. Skirmish works without internet on the original, so many of them must already have an offline answer.

## Two ways in

| | A. Our own session object | B. The library's own session |
|---|---|---|
| Idea | Replace the object with ours | Give the library's `Session::Host` and `Session::Connect` a local address |
| We write | 8 working functions, the lookups and the connection | A small relay that speaks its protocol, plus the data the lobby normally returns |
| Evidence | This map | `0x1444eab90`, `0x1444e6460`; the join data brings a relay address (`0x1444f9080`) |
| Main cost | The 33 direct calls | The library's internal state |

**Recommendation: A.** It is likely smaller, does not depend on the official protocol and works the same on the three systems. B stays as a fallback if the direct calls turn out to be too many.

### Leftovers from older versions

- **"MPGameSetup", game mode 5** (`0x140911020`, registered at `0x1402c0b1c`): on entry (`0x140911270`) it reads "GameSettings", takes the Game CRC and calls the match's host or join directly, depending on a flag. It is the best example to follow. It still goes through the current session object, and whether anything opens it is unknown.
- **`doMPSetup(useESO, useRelicLink)`** (`0x140680ed0`): ruled out as a hidden LAN mode. It checks for a network route and then opens mode 28 or 29 depending on the first value; it has no direct-connection branch.

## Next

1. List the 33 direct calls one by one: what each asks and what a LAN match should answer.
2. Follow a skirmish from the button to the start, to see which answers the offline case already gives.
3. Describe the player object the lookups return.
4. Compare with *Age of Mythology: Extended Edition* (Esteban is downloading it), as a reference only: does it keep an older session object, and how did its LAN screens work?
5. Then write the connection itself, outside the game, with tests: it needs no Mac turn.

The addresses are valid only for this buildid.
