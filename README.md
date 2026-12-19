# rosegold-civmc

A CivMC scripting API built on Rosegold. It retains movement, inventory,
crafting, enchanting, chat, and permitted player observations while withholding
world queries and raw client access.

With Rosegold 0.13.0, it supports Minecraft 1.21.8, 1.21.9, 1.21.11, 26.1,
26.2, 26.3, 26.4, and 26.4.1. See [Browser viewer](#browser-viewer) for the viewer's
supported versions.

Start with [example-civmc](https://github.com/RosegoldMC/example-civmc), or add
`rosegold-civmc` from `RosegoldMC/civmc.cr` to your shard dependencies.

```crystal
require "rosegold-civmc"

bot = Rosegold::CivMC::Bot.new
begin
  bot.join_game
  puts "Connected as #{bot.username}"
  bot.wait_ticks(20)
ensure
  bot.disconnect("Script finished") if bot.connected?
end
```

The default address is `play.civmc.net:25565`. Pass another `host:port` to the
constructor for testing; changing the address does not change the API policy.
Authentication uses Rosegold's Microsoft device-login flow. Keep its token cache
private and out of version control.

## Local testing without authentication

For a local test server running `online-mode=false`, pass a username:

```crystal
bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Player_1")
```

The username must be 1 to 16 letters, digits, or underscores. The facade derives
the UUID an offline-mode server assigns (Java's
`UUID.nameUUIDFromBytes("OfflinePlayer:" + name)`) and skips Microsoft
authentication. A server that authenticates players rejects it, and it does not
change the API policy. `Bot.join_game` takes the same `offline:` argument.

## What scripts can observe

The [rules snapshot](server-rules/civmc.md) is a dated copy of Discord text, not
current first-party rules, and it permits inventory, selected hotbar
slot, own location, health, hunger, potion effects, experience, boss bars,
server-provided chat, kick reasons, player logins/logouts, and the server tab list. The tab list is a permitted category; the rules do not
say which entry fields are covered.
The direct mount exception exposes only its type and location through `riding`.
Use `tab_list`, `boss_bar_states`, and `disconnect_reason` for those observations.

The facade composes `Rosegold::Bot` and explicitly exposes reviewed operations.
Inventory and container wrappers do not expose their client or the unrestricted core menu. They return
restricted wrappers instead.
There is no `client`, `world`, `block_at`, `entities`,
other block/entity query, raw packet subscription, gamemode getter, recipe
registry, or raw coordinate pick (`pick_item_from_block`). Core rosegold
recipes that use those do not compile through the facade.

`pick_block(include_data = false)`, `pick_block(look, ...)`,
`pick_block(yaw, pitch, ...)` and `pick_block(expected : Vec3i, ...)` middle-click
only the block the crosshair actually hits, with reach and occlusion as in
vanilla. The Look, yaw/pitch and `expected` forms aim first; `expected` is an
aim hint, and whatever the crosshair hits is picked. A script sees the result only
through the bot's own inventory and selected slot; core's TRACE packet log, an
operator diagnostic, also records the picked position. The raw coordinate pick stays
excluded because a vanilla client can only pick the block under its crosshair.

`estimated_break_ticks(block_name, *, buffer_ticks = 0, on_ground = true,
submerged = false, creative = false)` sizes a dig hold. It reads the held
main-hand item (tool tier, Efficiency), the bot's own Haste, Conduit Power and
Mining Fatigue, Aqua Affinity on its own helmet, and the server's block tags
from configuration (static data). It makes no direct world or block lookup and
returns an `Int32`. You name the block and declare `on_ground`, `submerged`
(eyes in water), and `creative`, so it never reads the ground, the water, or the
gamemode. Server attribute modifiers are not included; the estimate can differ
from what the server applies. A result of 0 means no timed hold (creative, an
unbreakable block such as bedrock, or zero speed): don't dig. An instant break
returns 1. `buffer_ticks` must be zero or positive and is only added to a
nonzero estimate. A held dig's Float32 progress can need a few ticks more than
the estimate, and the destroy delay after a previous break is separate.

`dig_until_wear(block, face = nil, *, block_name = nil, cap_ticks = nil,
late_ticks = 10, on_ground = true, submerged = false)` holds a dig on *block* and returns a `DigCue`: `Worn`,
`Unconfirmed`, `NotDiggable`, `NoTool`, `ToolChanged`, or `Disconnected`. It
releases within a tick of the core moving off the block (its break finished,
an instant break, or the crosshair moved; a START on a newly exposed or newly
aimed block can still go out in that tick, so aim where that is harmless), when
the tool changes, or a cap passes (`cap_ticks`, or
`estimated_break_ticks` for `block_name` with the declared
`on_ground` and `submerged`, plus 8; a named instant break with no `cap_ticks` is a one-tick tap, and passing
`cap_ticks` overrides it); a release with no cue yet waits up to `late_ticks`
for late wear. A drop in durability can end the hold sooner. If `block_name` is
given and the core still stages *block*, wear before the estimated break tick
is treated as late wear from an earlier action and does not end the hold;
pass `cap_ticks` and leave `block_name` out when server attributes make breaks
faster than the estimate.
`Worn` is a cue, not proof of a break, and `Unconfirmed` is not a failure.
`move_to_cell(x, z, stuck_timeout_ticks = 60, tolerance = 0.1)` walks to the
center of column `(x, z)`. It returns whether the bot's feet ended within
horizontal tolerance and no more than 0.5 blocks below their starting height.

Forbidden calls fail during Crystal compilation. Compile-failure tests cover
nested handles, callbacks, connection returns, and newly added core methods.
There are no catch-all method or event forwarding hooks.

This prevents accidental access through the facade. It is not a sandbox against
code that deliberately imports the core or reopens classes. Scripts must still
follow CivMC's rules, including the prohibition on direct combat assistance.
Human-client mapping and rendering exceptions do not permit environmental data
to feed bot decisions. No staff approval is implied, and rules may have changed
since the snapshot. Check CivMC's current rules before you run a script.

## Mining and placing

`dig(ticks, block, face = nil)` and `start_digging(block, face = nil)` take a
`Rosegold::Vec3i` and aim at the center of one face of that block. Pass a
`BlockFace` to choose it, for example `:top` for a block in the floor. Without
one, the face comes from the block coordinate and the bot's own eye position:
Top or Bottom when the eye is over or under the block's footprint, otherwise the
side facing the eye on the axis where the eye is farther from the block center
(x wins a tie). That suits trunks, columns, and walls seen from the front; pass
the exposed face otherwise. The aim point uses nothing from the world, so the
call does not check that the block exists, is reachable, or that
the face is uncovered. A block between the eye and the chosen face can be
hit instead, and if the target is air the attack ray continues to whatever lies
behind it.
The `Vec3d`, `Look`, and `nil` overloads are unchanged.

`place_block_against(block, face = :top)` aims at one face. `BlockFace` members
are `Bottom`, `Top`, `North`, `South`, `West`, and `East`. `BlockFace` is a
top-level enum: write `BlockFace::Top` or the symbol `:top`, never
`Rosegold::BlockFace`.

`place_until_used(block, face = :top, *, window_ticks = 20)` queues one
`place_block_against` use and never retries. It watches the held stack for
`window_ticks` tick waits after aiming and returns a `PlaceCue`: `Used` (the
count dropped between consecutive samples), `Unconfirmed`, `NothingHeld`
(no tap), `ItemChanged`, or `Disconnected`. `Used` can come from an earlier
placement's late update; it doesn't prove this tap placed anything or identify a
cell. `Unconfirmed` is not proof of failure: creative mode keeps the count, a
pickup and use in the same sample can hide a drop, or the update can arrive
late. Retry only from a fresh aim.

Each call below is independent; its comment gives the starting position and
selected item. Size each hold to the break: an unenchanted iron axe, used on
the ground in survival, breaks an oak log in 10 ticks (Efficiency or Haste make
it faster). After a break the held attack skips five eligible ticks, then
starts on whatever the ray hits next (dirt behind the log, the next log up), so
hold the break time plus 1 to 4 ticks.

```crystal
# Feet at (11, 64, 20), unenchanted iron axe selected: cut the side of the log to the west.
bot.dig(12, Rosegold::Vec3i.new(10, 64, 20), BlockFace::East)

# Feet at (10, 64, 20) in the cleared trunk cell, unenchanted iron axe selected: cut the log overhead.
bot.dig(12, Rosegold::Vec3i.new(10, 66, 20), :bottom)

# Feet at (11, 64, 20), sapling selected, (10, 64, 20) empty: plant on the dirt.
cue = bot.place_until_used(Rosegold::Vec3i.new(10, 63, 20), :top)
```

`move_to` can raise `Rosegold::Physics::MovementStuck` when the path runs
straight into a trunk or the target is inside one. It counts consecutive ticks in
which the bot moves less than 0.001 blocks; a glancing path slides around the
trunk, and `stuck_timeout_ticks <= 0` disables the check. The bot is two blocks
tall, so before it steps into a trunk cell both the feet-level log and the
head-level log above it must be gone. Cutting only the lower one still blocks it.

## Events

`on`, `off`, `once`, and `wait_for` accept only these event types:

- `Rosegold::Event::Tick`, `HealthChanged`, `ExperienceChanged`, `Died`, `PlayerJoined`, and `PlayerLeft`.
- `Rosegold::Clientbound::SystemChatMessage`, `PlayerChatMessage`, `DisguisedChatMessage`, `SetContainerContent`, `SetSlot`, and `BossEvent`.
- `Rosegold::CivMC::ContainerOpened`, whose `menu` is restricted.

Use the fully qualified namespace for each type. Handlers execute synchronously;
spawn work that waits for ticks or packets. Server chat events exclude messages
created locally by the spectator client.

## Shared Civ helpers

The facade includes the opt-in helpers from
[rosegold-civ-common](https://github.com/RosegoldMC/civ-common.cr).

`elevator(target_y, timeout_ticks: 1200)` uses jump upward and
sneak downward at a known elevator. Supply the destination and stand at the
correct elevator first. Completion is observed from own Y position. Stalls,
falls, disconnect, and timeout raise `CivCommon::MovementError`.
Click-configured elevators are not supported.

`raise_level_with(item_name, target_level, timeout_ticks: 1200, cancellation: nil)`
selects a carried item, looks upward, and taps use every two ticks. It returns
`CivCommon::ExperienceResult` with `completed?`, `reason`, and `final_level`.
It stops on the observed target level, depletion, a changed hand/slot, timeout,
cancellation, or disconnect. It assumes no XP yield and performs no crafting,
withdrawal, or repair.

Both helpers release their inputs on exit. The XP helper restores its pitch and
selected slot when connected unless another operation changed them; inventory
swaps are not undone. Give a helper exclusive control of movement, look,
selection, and item use. See the shared library for XP cancellation and timing limits.
These helpers still need live verification for the server's current plugins.

## Human spectator

`start_spectating(port: 25566)` starts a loopback-only viewer;
`stop_spectating` stops it. Stop the viewer in `ensure`. Scripts receive no relay
or raw client object. Connect a normal Minecraft client to `localhost:25566`.

## Browser viewer

The browser viewer comes from [rosegold-viewer](https://github.com/RosegoldMC/rosegold-viewer)
and is opt-in. It is not loaded by `require "rosegold-civmc"`:

```crystal
require "rosegold-civmc"
require "rosegold-civmc/viewer"

bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Player_1")
begin
  bot.join_game
  if url = bot.start_viewer
    puts "Viewer: #{url}"
  end
  bot.wait_ticks(200)
ensure
  bot.stop_viewer
  bot.disconnect("Script finished") if bot.connected?
end
```

`start_viewer(port: nil, textures: :vanilla)` serves on loopback only and is
read-only: it never takes control of the bot. It returns the URL, or `nil` if the
listener did not start, for example because the port is taken. Invalid
arguments, such as a port outside 1 to 65535, raise `ArgumentError`. Calling it
again before `stop_viewer` raises, so call `stop_viewer` before starting again.
The viewer needs its calls on the bot's scheduler thread, so call `start_viewer`
and `stop_viewer` from the script's own fiber, not another thread. The browser
downloads textures from a CDN.

The browser asks for a pairing secret, which the script never receives. Pairing
with it authorizes the whole world feed (chunks, entities, and the HUD), so it is
for the operator only. There are two ways to get it:

- Set `ROSEGOLD_VIEWER_SECRET` to 64 lowercase hex characters (for example,
  `openssl rand -hex 32`) to keep the same secret across restarts. The facade
  then prints nothing. Pass a fixed `port:` for a URL that stays the same, or
  print the returned URL, which is not secret. A set but invalid value raises
  `ArgumentError` without echoing it.
- Leave it unset. The viewer then generates a secret and prints the URL and
  secret to stdout only when stdout is a terminal. With stdout redirected, it
  prints nothing, so set the variable to be able to pair.

rosegold-viewer 0.10 renders Minecraft 26.1 (protocol 775), 26.2 (776), 26.3
(777), 26.4 (778), and 26.4.1 (779). On other supported versions the facade can join, but the browser
shows the version as unsupported.

The maintainer treats the viewer as a human-only view. The script must not read,
act on, or log anything it shows, and must not read or set `ROSEGOLD_VIEWER_SECRET`.
Like the rest of the facade, this is a policy boundary, not a sandbox: it does
not stop code that deliberately reads the environment or connects to the
viewer itself. This library does not claim staff approval.

## Development

Run `shards install`, `crystal spec`, `python3 spec/compile_boundary.py`, and
`crystal tool format --check`.
Read [MIGRATION.md](MIGRATION.md) before moving an existing core bot.
Coding agents: see [AGENTS.md](AGENTS.md).
