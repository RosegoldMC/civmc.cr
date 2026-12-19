# Migrate a CivMC bot

Replace the application's direct `rosegold` dependency with `rosegold-civmc`
from `RosegoldMC/civmc.cr`. Use the revision or version selected by the example
repository, then resolve and commit the application's dependency lock.

Change `require "rosegold"` to `require "rosegold-civmc"` and
`Rosegold::Bot.new(...)` to `Rosegold::CivMC::Bot.new(...)`. Omitting the address
selects `play.civmc.net:25565`. Connection helpers return or yield the restricted
bot. Keep the existing `ensure` disconnect.

Most movement, item-use, inventory, crafting, and enchanting calls retain their
arguments. Some operations intentionally return `nil` where the core returned
an internal object or incidental result; inspect permitted observations to
confirm a workflow. In particular, do not use `chat`'s return value as a delivery
or server-acceptance acknowledgement.

The [rules snapshot](server-rules/civmc.md) is dated, we did not verify a
current first-party copy, and no staff approval is implied. Moving
to this shard does not make a script legal. Go through the
[bot legality checklist](guide/bot-legality.md) for each script.

## 0.4.3

0.4.3 uses Rosegold `~> 0.13.0`, adding Minecraft 26.4.1 (protocol 779), and
rosegold-viewer `~> 0.10.0`, which renders it with the v6 texture packs. The
viewer update also brings 0.9's full-window view and touch inventory controls.
The core's `Bot` and interaction code didn't change, so the facade surface is
the same and scripts need no changes.

## 0.4.2

0.4.2 moves to rosegold-viewer `~> 0.8.0`. The viewer adds Minecraft 26.2
(776) and loads the v5 texture packs, whose smaller atlas format older viewers
cannot read. Scripts need no changes.

## 0.4.1

0.4.1 uses Rosegold `~> 0.12.0`, adding Minecraft 26.4 (protocol 778), and
rosegold-viewer `~> 0.7.0`. The viewer renders 26.1 (775), 26.3 (777), and
26.4 (778) with the v4 texture packs. No new core methods are exposed through
the facade, and existing scripts need no API changes.

The core update fixes aiming at internal outline seams and 26.3 spectator
startup and login encoding. Its 26.4 support includes the new login framing,
item components, menu IDs, and synchronized movement and interaction attributes.
The facade keeps explicit hand selection and the existing observation boundary.

## 0.4.0

0.4.0 adds two helpers composed from existing behavior, with no new world reads.
`dig_until_wear(block, face = nil, *, block_name = nil, cap_ticks = nil,
late_ticks = 10, on_ground = true, submerged = false) : Rosegold::CivMC::DigCue`
releases the dig on a wear cue, when the core moves off the block (within a tick;
a newly exposed or newly aimed block can still get a START in that tick), at the
cap, or when the tool changes. The cap is `cap_ticks`, or the break estimate for
the declared `on_ground` and `submerged` plus 8. A named instant break with no
`cap_ticks` is a one-tick tap; passing `cap_ticks` overrides it. If `block_name`
is given and the core still stages the block, wear before the estimated break
tick is treated as late wear from an earlier action and does not end the hold.
Wear is a cue, not proof of a break; `Unconfirmed` is not a failure.
`move_to_cell(x, z, stuck_timeout_ticks = 60,
tolerance = 0.1) : Bool` walks to the center of column `(x, z)` and returns
whether the bot arrived within horizontal tolerance with its feet no more than
0.5 blocks below their starting height.

`estimated_break_ticks(block_name, *, buffer_ticks = 0, on_ground = true,
submerged = false, creative = false) : Int32` is now available. It reads the
held main-hand item, the bot's own status effects, Aqua Affinity on its own
helmet, the server's block tags from configuration, and a block name you pass;
it makes no direct world or block lookup. Declare `on_ground`, `submerged` (eyes
in water), and `creative` yourself. Server attribute modifiers are not included,
so the estimate can differ from what the server applies. A result of 0 means no
timed hold (creative, unbreakable, or zero speed); don't dig. `buffer_ticks`
defaults to 0, unlike core's 10. It must be zero or positive and is not added
to a 0 result.

`dig(ticks, block, face = nil)` and `start_digging(block, face = nil)` take a
`Rosegold::Vec3i` and aim at the center of one face. An explicit `BlockFace`
(`Bottom`, `Top`, `North`, `South`, `West`, or `East`) picks that face. Without
one, the face comes from the coordinate and the bot's own eye position only: Top
or Bottom when the eye is over or under the block's footprint, otherwise the side
facing the eye on the axis with the larger offset (x wins a tie). Pass a face for
floor blocks. Nothing checks that the face is uncovered: a block in front of it
can be hit instead, and if the target is air the attack ray continues to
whatever lies behind it. `place_block_against(block)` now defaults to the top face.
`place_until_used(block, face = :top, *, window_ticks = 20) : Rosegold::CivMC::PlaceCue`
queues one use and watches for a drop between consecutive held-count samples
(`Used`, `Unconfirmed`, `NothingHeld`, `ItemChanged`, `Disconnected`). It never
retries. `Used` can come from a late update for an earlier placement and doesn't
prove this tap placed anything or identify a cell.
`move_to` can raise `Rosegold::Physics::MovementStuck` when the path runs
straight into a trunk or the target is inside one. The bot is two blocks tall, so
cut both the feet-level and the head-level log before stepping into a trunk cell.
`BlockFace` is top-level: write `BlockFace::Top` or `:top`.

The guides now state that `dig(ticks)` holds attack for `ticks`
tick waits and keeps going after a break, that mining and placing use the
selected main-hand item, that the facade's `use_hand` and `start_using_hand`
default to `:main_hand` with no automatic off-hand fallback, and that
`hotbar_selection=` takes 1 through 9. `move_to` doc comments now state that
the target y is ignored and when the call returns without arriving. Core
recipes that use `block_at`, `world`, `client`, or `entities` do not compile through the facade.

The viewer dependency moves to rosegold-viewer 0.6.1, which draws glass panes
and iron bars with their real shapes instead of full cubes.

## Calls that need review

| Existing use | Migration |
| --- | --- |
| `bot.client`, `bot.world`, block/entity scans, arbitrary packet subscriptions | Remove from CivMC scripts. Configure already known targets and confirm through allowed state. |
| Raw inventory/menu/client access | Use `bot.inventory`, `open_container_handle`, and the restricted menu operations. Inventory reads are detached snapshots. |
| `Rosegold::Event::ContainerOpened` | Subscribe to `Rosegold::CivMC::ContainerOpened`; its `menu` is restricted. |
| Core `SpectateServer` setup | Use `start_spectating` and `stop_spectating`; stop in `ensure`. |
| Gamemode, direct recipe-registry access | Not exposed. Use the supported action DSL and inventory outcomes. |
| `pick_block`, `pick_item_from_block(pos)` | `pick_block` (also with a `Look`, yaw/pitch, or an expected `Vec3i` to aim at) picks only the block the crosshair hits and returns `nil`; confirm through your inventory and selected slot. `pick_item_from_block(pos)` is not exposed because it can pick a block the crosshair is not on. |
| Mining-time estimates (`estimated_break_ticks`) | Use `bot.estimated_break_ticks("oak_log", on_ground: true, submerged: false, creative: false)` with a caller-named block and caller-declared state; it makes no world read. To attempt a break, use held `start_digging` with `stop_digging` in `ensure`, or a bounded `dig`, at a configured target. `dig_until_wear` holds and watches for a durability drop, which is a wear cue, not proof of a break, and arrives a round trip late. Wear can also come from hitting an entity or a delayed update for an earlier action. A pickup shows that something dropped. Neither shows which block, and missing wear or a missing drop is unconfirmed (Unbreaking, zero-hardness blocks, a tool without mining wear, creative mode, or an update still on its way). |
| `attack`, `dig`, and `start_digging` near players | They are the attack button and can hit a reachable entity instead of the intended block. Do not use them in combat. See the checklist. |
| Custom elevator/XP loops | Consider `elevator` or `raise_level_with`; read their preconditions and result semantics first. |

The supported event list is in [README.md](README.md). An arbitrary core event
will fail to compile against the facade. Newly added core methods are not
forwarded automatically.

Do not pass an existing unrestricted bot/client into the CivMC constructor.
Construct the facade directly. Low-level core scripts need an explicit review;
changing the namespace alone cannot establish rule compliance.

Semantics here follow Rosegold 0.13.0. Check the resolved version in the
application's `shard.lock` before relying on timing or mining behavior from
newer docs.

Version 0.3.0 moves the core pin to `225f3dd`. Its core documents that
`stop_digging` and `stop_using_hand` take effect when the next tick processes
them, that a `use_hand` tap is dropped during an active use or a staged break,
and that a held `start_digging` follows vanilla cadence. To tap after a break,
call `stop_digging`; after a held use, call `stop_using_hand`; then wait one tick.
The facade adds no new core methods.

0.3.0 also adds `offline:` on the constructor and on `join_game` (named only) for
`online-mode=false` test servers. Subclasses that define only
`initialize(address : String)` keep working with `join_game` without `offline:`.
An opt-in `require "rosegold-civmc/viewer"` adds `start_viewer(port: nil,
textures: :vanilla) : String?` and `stop_viewer` for a human-only browser view.
`start_viewer` returns only the URL, or `nil` if the listener did not start;
invalid arguments or an invalid `ROSEGOLD_VIEWER_SECRET` raise `ArgumentError`.
The pairing secret never reaches the script: the operator sets
`ROSEGOLD_VIEWER_SECRET`, or a generated secret is printed only to a terminal.
Call `stop_viewer` before starting again. rosegold-viewer 0.4 renders only 26.1
(775) and 26.3 (777); other versions show as unsupported in the browser. Both
additions are additive, and the viewer adds a `rosegold-viewer` dependency.

From version 0.2.0, `elevator` accepts only the destination and optional
`timeout_ticks`. Remove `cancellation:` from elevator calls. XP consumption
still supports cancellation through `raise_level_with`.

Compile the migrated bot, run its local tests, then verify plugin-dependent
behavior on a controlled server. A successful build is not live-server proof.
