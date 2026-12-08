# Last to Leave the Avanto

A Roblox survival game about Finnish ice swimming. Jump into the *avanto* (an ice hole),
stay in as long as you can and climb out before you freeze. Then warm up in the sauna,
train your Resistance on the ice benches, and do it again.

**Loop:** Avanto → Sauna → Training → repeat. The player gets stronger every round.

## How it plays

| System | What happens |
|---|---|
| **Cold** | In the water, cold rises toward 100 %. At 100 % you freeze and lose the Frost you haven't claimed. |
| **Frost** (currency) | Frost builds up while you're in the water. You keep it only if you climb out before freezing. |
| **Resistance** (strength) | You train Resistance on ice benches. Every bench is open to everyone; your Resistance sets your training level (6 levels), and the level sets Resistance per second. With more Resistance you last longer and earn more Frost. (In code and saves the stat is still called `sisu`.) |
| **Sauna** | Melts cold away fast. |
| **Rounds** | With 2+ players in the main avanto, the last one in wins a Win and bonus Frost. |
| **Ranked** | 3+ players in the ranked pool start a match. Until then the ranked water gives no cold and no Frost. After 60 s comes sudden death: the cold doubles every 30 s. The winner earns Trophies. |
| **Buckets** | Splash ice water on other swimmers to raise their cold. |
| **Progression** | Bucket shop, upgrades (Ice Coach, Thick Skin, Frost Greed, Sauna Lover), daily reward streak, game passes. |
| **Manor** | The big house with all the shops. Seven stalls stand side by side, each with its own shopkeeper NPC whose head follows you. Inside the Manor you get +5 Frost every 2 s. |
| **Manor shops** | Warm-Up Shop (towel, cocoa, wool socks…) and Boost Bar (timed Frost/Resistance boosts): one-use items that go into a bag on the HUD. Style Shop: trails. The best items cost Robux. Warm-up items are off in Ranked. |
| **World** | The Manor sits at the top of a hill; a straight street with the statue of the #1 player, the Bucket Shop and a covered market (Frost and Resistance packs) leads down to the lake. There everything you play surrounds the avanto on one wooden ring: a modern glass-front sauna on one side, a curved row of training benches facing the swimmers on the other, and a boardwalk to the ranked pool. The global leaderboards (best time, wins, trophies) hang on the Manor walls. |

Supports PC, phone, tablet, console (controller) and VR. It is tuned for 20 players on low-end phones.

## Code structure

```
src/
├── shared/                  ReplicatedStorage.Shared — used by server and client
│   ├── Config.luau          every tuning number and item list (no logic)
│   ├── GameMath.luau        the game's rules as pure functions (cold, survival, rewards)
│   └── Format.luau          numbers → "1.2K", seconds → "01:15"
│
├── server/                  ServerScriptService
│   ├── Server.server.luau   entry point: player join/leave, autosave, starts the systems
│   └── ServerModules/
│       ├── PlayerData       save/load (DataStore), stats sent to the client
│       ├── Zones            where a player is: water, sauna, manor, training bench
│       ├── Runs             core loop at 10 Hz: cold, Frost, freezing, training
│       ├── Rounds           "last one in" rounds in the main avanto
│       ├── Ranked           ranked match state machine (waiting → countdown → live → ended)
│       ├── Buckets          ice-water splashing, server-side hit detection
│       ├── Shop             purchases, daily reward, Robux receipts
│       ├── Items            Manor shops: one-use items, timed boosts, trails
│       ├── Leaderboards     world top 50 boards + champion statue
│       └── AntiCheat        pulls back impossible movement (speed, teleport, flying, leaving the map)
│
└── client/                  StarterPlayerScripts
    ├── Client.client.luau   entry point: starts modules, one per-frame loop
    └── ClientModules/
        ├── UI, Sound        small shared helpers; UI also picks the screen layout (desktop / tablet / phone)
        ├── Hud              left stat column + top panel (timer, cold bar)
        ├── Menus            the pop-up window: shops, upgrades, rewards, guide, records
        ├── Bag              one-use items under the top panel (tap = use)
        ├── Messages         toasts and big banners
        ├── LiveRuns         live list of who is in the water
        ├── Splash           throwing (mouse, touch, controller, VR hand aim)
        ├── WorldLabels      per-player 3D text: name tags, shop prompts, "YOU" rows
        ├── Effects          screen frost, snow, breath/steam, quality scaling
        ├── Controls         controller shortcuts and button hints
        ├── ShopKeepers      Manor shopkeeper NPCs turn their heads toward you
        └── Border           red stripes on the map's edge wall when you walk up to it
```

Each module has one job, and the file comment at its top says what that job is.
The two entry scripts are short and show how the modules connect.

## Technical notes

- **The server decides everything.** The client only sends inputs: aim direction, menu actions.
  Cold, Frost, hits and purchases are all calculated and checked on the server.
- **Robux purchases can't be faked or doubled.**
  - Robux rewards come only from Roblox's own purchase signals, never from a remote.
    Items that cost Robux have no Frost price, so the Frost shop actions refuse them.
  - A finished game-pass purchase is double-checked with `UserOwnsGamePassAsync` before the pass turns on.
  - `ProcessReceipt` remembers the last 50 purchase ids in the save, so a repeated receipt is never granted twice.
    It reports "granted" only after the save went through, and it waits if the player's save didn't load.
  - The `Action` remote accepts only short strings and is rate-limited (8/s, bursts of 16).
- **Anti-cheat that never bans.** On Roblox your character's position comes from your own device, so lag
  can look like cheating. The server checks movement 4 times a second: a speed budget (walking speed + 30 %,
  2 s of lag allowance), flying (3 s in the air without falling, far from any ground) and leaving the map.
  A cheater is pulled back to their last spot on the ground, and the server holds the character for 1 s so the
  cheat can't undo it. No kicks or bans: a wrong correction costs a legit player one step, never the game.
- **One source of truth for rules.** `GameMath` holds pure functions used by both sides,
  so the HUD's "you survive ~1:30" always matches what the server will do.
- **Zones by math, not Touched events.** The server checks each player's position against
  invisible box and cylinder parts 10 times a second. This is steady and cheap.
- **Network budget.** Cold replicates in whole percents. Unclaimed Frost is sent at most
  4×/s. Leaderboards redraw only when their contents change.
- **Performance on phones.**
  - Snow is spawned only around the local camera, about 400 particles instead of about 7,600.
  - Phones start in a light mode. Other devices switch to it automatically if FPS drops below 35.
  - Effects on far-away players are turned off.
  - Forest models stream in and out with StreamingEnabled.
  - Built for a full 20-player server: only splashes near your camera are drawn (fewer drops in light mode,
    at most 6 other arcs at once), overhead tags and trails of far-away players are off, tags and screen
    effects are rewritten only when their value changes, and the Glacier Bucket glows with Neon instead of
    a dynamic light.
  - Leaderboards read the world lists at most every 30 s, so busy servers stay under DataStore limits.
- **Saving.**
  - Each player's save is one DataStore key. Loading retries up to 3 times, and saving uses `UpdateAsync`.
  - Autosave runs every 2 minutes and again on `BindToClose`, which waits until every save has
    finished (up to 25 s). One player's save never runs twice at once: a second request waits and writes
    the newer data.
  - Timers the server sets (daily reward, shield, boosts) are compared with the server's clock on the
    client, so a phone with the wrong time still shows them right.
  - OrderedDataStores hold the world top lists. They are written only when a value increases.
- **Screen layouts.** The HUD is built once at 1400 × 820 and scaled with one `UIScale`.
  `UI.onLayout` tells each module when the layout changes, and the module moves its own parts.
  - Phone: smaller left cards and top panel, menu buttons in one column at the right edge,
    no Live Runs panel (it would cover the touch joystick), a menu window that fits the screen.
  - Tablet: bigger UI scaled from the short side of the screen.
  - Every layout stays below Roblox's top-bar buttons (`GuiService.TopbarInset`). The game is landscape only.
- **Map border without polling.** Invisible walls close the map (an always-loaded model, so they
  collide even with streaming). Each wall has a thin trigger slab on its inner side. Nothing runs
  until your character touches a slab; only then does a per-frame loop draw red diagonal stripes
  (Beams) on the wall, fading in from about 2 m to full at about 1 m. The loop removes them and
  stops itself when you step away.
- **Cheap NPCs.** Shopkeepers are fully anchored rigs. Each client turns their heads with CFrames,
  so there are no physics or network costs.
- **Console and VR.**
  - Everything works with a controller: ContextActionService bindings and gamepad menu selection.
  - VR players aim with their right hand.
  - Camera shake, blur and flashes are turned off in VR for comfort.

## Running it

The map (terrain, buildings, zone parts) lives in the place file. This repo holds the code.

1. Open the place in Roblox Studio.
2. Optional: with [Rojo](https://rojo.space), run `rojo serve` and connect from the Studio plugin
   to sync `src/` into the place.
3. Press Play. For a local multiplayer test, use **Test → Clients and Servers**.

In Studio, `ServerStorage.AvantoDebug` (a BindableFunction) lets you change values while testing.
For example, `_rankedMin = 1` starts a ranked match solo.

## How this was made

I designed the game and led its development: the concept, the core loop, the mechanics and
their balance, the map layout, the UI direction and all play-testing and iteration.

The Luau code was written with **Claude Code** (an AI coding assistant) under my direction.
I described each feature, reviewed the result in Studio, tested it and asked for changes until it
played the way I wanted. The refactor into this folder structure was done the same way.
