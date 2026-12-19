# Agent guide

For coding agents writing or reviewing a CivMC script, or changing this shard.
Humans will mostly want the [README](../README.md) and
[MIGRATION.md](../MIGRATION.md).

Start with the [bot legality checklist](bot-legality.md). It maps each clause of
the [rules snapshot](../server-rules/civmc.md) to code, script, operator, mod, or
unresolved.

## Ground rules

- The rules text is a dated snapshot. We did not verify a current
  first-party copy. Say so when you report on legality.
- Do not infer staff approval or permission. A method existing, a build passing,
  or a rule being silent is not permission.
- No bypass. Do not import `rosegold` for access the facade withholds, reopen
  classes, add `method_missing` or forwarding, or reach the composed core bot.
- Do not widen the API, change behavior, or change the Rosegold requirement in
  `shard.yml` unless the maintainer asked for exactly that.
- A new core method stays unavailable until someone reviews it here and adds a
  test for it.
- Do not guess what staff mean by "directly help during combat", which extra
  fields count under "and nothing else", or whether the spectator or browser
  viewer, or a hosted machine is acceptable. Mark them unresolved and leave the decision to
  the operator.
- No private routes, coordinates, accounts, or hosting details in examples,
  docs, or prompts.

## Writing a script

Check your application's `require` lines and `shard.lock`, then read the
installed facade and core sources. Use the timing notes below only if your
application resolves this repository's Rosegold requirement (`~> 0.13.0`).

- Use `Rosegold::CivMC::Bot` and `require "rosegold-civmc"`. Disconnect and
  release held inputs in `ensure`.
- Configure targets in advance: positions, containers, and routes come from the
  operator. The facade has no world or entity queries to find them.
- Confirm outcomes from the allowed observations only: inventory, own position,
  health, hunger, effects, EXP, boss bars, server chat, kick reasons, joins and
  leaves, and the tab list. See the [observation checklist](bot-legality.md#what-a-bot-may-read-l67-to-73)
  for extra event fields and menu data that are still Open.
- The bot may read its own inventory, including item durability
  (`Rosegold::Slot#damage` and `#durability` on the slots it returns). Snapshots
  are detached, so read again after each wait. To hold a dig and watch for wear,
  use `dig_until_wear` instead of a hand-rolled loop:

  ```crystal
  cue = bot.dig_until_wear(log, BlockFace::East, block_name: "oak_log")
  ```

  It returns a `Rosegold::CivMC::DigCue` (see the cue table below) and always releases: within a tick of
  the core moving off the block (its break finished, an instant break, or the
  crosshair moved), or at the cap. The core can still START a newly exposed or
  newly aimed block in that tick, so aim where that is harmless. With
  `block_name:` for an instant break (estimate 1) and no `cap_ticks:`, it is a
  one-tick tap; passing `cap_ticks:` overrides the tap. Declare `on_ground: false` or `submerged: true` for the
  derived cap as with `estimated_break_ticks`; pass `cap_ticks:` when the
  estimate misses something else, such as server attribute modifiers. Wear is a cue, not proof the block
  broke: it can come from hitting an entity, or from a delayed slot update for an
  earlier action, and it does not say which block. If `block_name` is given and
  the core still stages the block, wear before the estimated break tick is
  treated as late wear from an earlier action and does not end the hold. When
  server attributes make breaks faster than the estimate, pass `cap_ticks:`
  without `block_name:` so the block's own wear is never set aside.
  Wear can arrive a round trip late. `Unconfirmed` is not a failure: the block
  may still stand, Unbreaking may have skipped the damage, or the update is
  late. Zero-hardness blocks never wear the tool, and a tool without mining wear
  (a shield, a bow) cannot return `Worn` from breaking the block, though unrelated late
  wear, a tool change or a disconnect can give another cue. Do not repeat a hold on wear
  alone; confirm by a later observation. If the tool breaks, the main hand
  empties (`ToolChanged`); a replacement identical except for damage cannot be
  told apart.

  For pickups, compare `bot.inventory.count("oak_log")` before and after,
  re-reading it once per tick for a bounded number of ticks. A count that has not
  moved yet may still move.
- For mining, aim at a configured point or block, then use held `start_digging`,
  check allowed state, and `stop_digging` in `ensure`. A simple bounded `dig(ticks)` is
  fine. Size the hold with `estimated_break_ticks` instead of a hard-coded count.
  It reads the held main-hand item, the bot's own effects, Aqua Affinity on its
  own helmet, and the server's block tags, plus the block you name. Declare the
  rest: `on_ground: false` when airborne (five times slower), `submerged: true`
  if the bot's eyes are in water (without Aqua Affinity that is slower), and
  `creative: true` for creative timing. Server attribute modifiers are not
  included, so the server can apply a different time. A result of 0 means no
  timed hold (creative, an unbreakable block such as bedrock, or zero speed), so
  don't dig. `buffer_ticks` must be zero or positive. Float32 progress can need
  more ticks than the estimate; the `+ 1` below is a margin suited to an oak log
  with an iron axe, not a general bound, and slow breaks such as obsidian by hand
  under water need more. The 5-tick destroy delay after a previous break is separate.

  ```crystal
  ticks = bot.estimated_break_ticks("oak_log")
  bot.dig(ticks + 1, log, BlockFace::East) if ticks > 0
  ```
- `dig(ticks, block, face = nil)` and `start_digging(block, face = nil)` take a
  `Rosegold::Vec3i` and aim at the center of one face. Pass a `BlockFace` to
  choose it (`:top` for floor blocks). Without one: Top or Bottom when the eye is
  over or under the block's footprint, otherwise the side facing the eye on the
  axis with the larger offset from the block center (x wins a tie), which suits
  trunks, columns, and walls seen from the front; pass the exposed face otherwise.
  The aim point comes only from that coordinate and the bot's own eye position,
  and the call does not check that the block exists, is reachable, or that the
  face is uncovered. A block between the eye and the face can be hit instead; if the target is air, the attack ray continues to
  whatever lies behind it.
- `place_block_against(block, face = :top)`. `BlockFace` members: `Bottom`, `Top`,
  `North`, `South`, `West`, `East`. It is a top-level enum: write `BlockFace::Top`
  or `:top`, never `Rosegold::BlockFace`. For example, with an unenchanted iron
  axe on oak, on the ground in survival (10 ticks), `bot.dig(12, log, BlockFace::East)` cuts a log from the side,
  `bot.dig(12, log_above, :bottom)` cuts one overhead from inside a trunk cell, and
  `bot.place_block_against(floor_block, :top)` places onto the floor.
- Cue meanings and next steps. If a dig target is already gone, the ray can hit
  something behind it, and wear from an earlier action can still arrive. Observe
  again before repeating a hold, even if it returned `Unconfirmed`.

  | Cue | Meaning | Next |
  |---|---|---|
  | `DigCue::Worn` | Durability dropped. | Treat the block as probably broken; confirm by inventory or arrival. |
  | `DigCue::Unconfirmed` | No wear in the hold plus `late_ticks`. | Do not repeat on this alone; observe, then decide. |
  | `DigCue::NotDiggable` | `block_name` estimates zero speed (e.g. bedrock). | Skip the block. |
  | `DigCue::NoTool` | Empty hand or a tool without durability. | Select a tool first. |
  | `DigCue::ToolChanged` | Slot or held item changed (a break also does this). | Re-select and re-check. |
  | `DigCue::Disconnected` | Connection ended. | Stop. |
  | `PlaceCue::Used` | Held count dropped. | Treat it as probably placed; confirm by a later observation. |
  | `PlaceCue::Unconfirmed` | No drop in the window. | Not proof of failure; retry only from a fresh aim. |
  | `PlaceCue::NothingHeld` | Empty hand; nothing was done. | Select the item first. |
  | `PlaceCue::ItemChanged` | Slot or held item changed. | Re-select and re-check. |
  | `PlaceCue::Disconnected` | Connection ended. | Stop. |
- Coordinates: +x is east and +z is south (`BlockFace::East`, `BlockFace::South`).
  A block cell's y is that block itself. A bot standing on a floor block at
  y = F has feet at y = F + 1. `move_to_cell` takes x and z as the destination
  and only compares feet y to the starting feet y.
- Bound every wait with a deadline and `connected?`; `wait_tick` returns the
  same on a timeout as on a tick. Use `Time.instant`, not `Time.monotonic`:

  ```crystal
  deadline = Time.instant + 10.seconds
  until ready?
    break if !bot.connected? || Time.instant >= deadline
    bot.wait_tick
  end
  ```
- To place or plant, use `place_until_used(block, face = :top, *, window_ticks = 20)`
  instead of polling the held count yourself:

  ```crystal
  cue = bot.place_until_used(floor_block, :top)
  stack_shrank = cue.used?
  ```

  It queues one use, never retries, and watches for a drop between consecutive
  held-count samples after aiming. `Used` can come from a late inventory update
  for an earlier placement, so it doesn't prove this tap placed anything or
  identify a cell. `Unconfirmed` is not proof of failure: creative mode keeps
  the count, a pickup and use in the same sample can hide a drop, or the update
  can arrive late. Retry only from a fresh aim.
- `move_to` steers x and z only and ignores y. A `Vec3i` means the column center.
  It waits for arrival but can return without arriving: physics paused at the
  call (a pause during the move does not end it), another move replaced it, a manual control grant, or a disconnect. Use
  `move_to_cell(x, z)` for a column center: it returns false on a stuck move, a
  missed arrival, or feet more than 0.5 below where they started. True means
  within tolerance when it returns; momentum can still slide the bot slightly. Move one axis-aligned leg at a time between known cells and
  stop or back off on false; a diagonal path can step off a narrow walkway.
- `move_to` can raise `Rosegold::Physics::MovementStuck` when the path runs
  straight into a trunk or the target is inside one. It counts consecutive ticks
  moving less than 0.001 blocks; a glancing path slides around, and
  `stuck_timeout_ticks <= 0` disables the check. The bot is two blocks tall:
  before it steps into a trunk cell, both the feet-level log and the head-level
  log must be gone. A pickup does not show which of them broke.
- `wait_tick` and `wait_ticks` always return `nil` here. A timed-out wait looks
  the same as a tick, so loops that wait on a condition need a bound.
  `connected?` is a local connection check whose policy status is still Open
  in the checklist.
- `dig(ticks)` holds attack for `ticks` tick waits (a wait can time out), then
  releases. It has no `ensure`: if a wait raises, its own release is skipped and
  attack may stay held (a takeover or lifecycle reset can also clear it). It does
  not release when the block breaks. An eligible tick below is one with attack
  held on a non-air block the bot may mine, and no miss wait, active item use, or
  piercing weapon in the main hand.
  - After a staged survival FINISH, the hold waits 5 eligible ticks before the
    next START. Creative breaks wait too; the press tick can count as the first.
  - After an instant survival break, the hold can start the next block on the
    next eligible tick. It can retry the same block if that block stays or
    becomes targetable again, e.g. when the server refuses the break.
  - Air is never dug. In survival or adventure, an accepted fresh press on air or
    on nothing is a miss: a ten-tick wait that counts the press tick, so nine
    more ticks without START.
  - A fresh press is dropped during an active item use, with a piercing weapon
    such as a spear in the main hand, or during a miss wait. Those states pause a
    held attack, which resumes once eligible. In adventure mode the bot digs only
    with `can_break` on the held item.
- Choose `ticks` long enough for the target and short enough to end before the
  next block would break. Break time follows vanilla rules and depends on the
  main-hand item (<https://minecraft.wiki/w/Breaking>); size the hold with
  `estimated_break_ticks` (see above). Select the item first, e.g.
  `bot.inventory.pick!("iron_axe")`. `place_block_against` also uses the main
  hand. `use_hand` and `start_using_hand` default to `:main_hand` and take an
  explicit `:off_hand`; the facade has no automatic off-hand fallback.
- `hotbar_selection=` takes 1 through 9. Other values from 0 to 255 raise
  `ArgumentError`; integers outside that range raise `OverflowError` first. The
  write is ignored with a warning while a manual controller holds control.
- A timeout, a durability change, or a pickup does not show which block broke
  (see `dig_until_wear`). Inventory counts are aggregate and arrive later, after
  the pickup delay.
- Held `start_digging` can hit a reachable entity instead of the
  intended block.
  Conservative advice, not source text: keep the bot out of combat. L77 bans
  directly helping a player in combat, and the text does not define that.
- `use_hand` queues one tap for the next tick and does not wait for a result. It
  is dropped during an active use or a staged break. Before a tap, end a staged
  break with `stop_digging` or an active held use with `stop_using_hand`, then
  wait one tick. Use `start_using_hand` and `stop_using_hand` for holds.
- Event handlers run synchronously. `spawn` any handler work that waits for
  ticks or packets.
- Do not act on what the spectator or browser viewer shows.

## Local testing and the viewer

- For a local `online-mode=false` server, construct with
  `Rosegold::CivMC::Bot.new("localhost:25565", offline: "Player_1")`. The
  username is 1 to 16 letters, digits, or underscores. It does not change the API
  policy and works only where the server skips authentication.
- `require "rosegold-civmc/viewer"` adds `start_viewer(port: nil,
  textures: :vanilla)` and `stop_viewer`. It is loopback-only and read-only, and
  returns only the URL (`String?`, nil if the listener did not start). Invalid
  arguments or an invalid `ROSEGOLD_VIEWER_SECRET` raise `ArgumentError`, and a
  second start raises until `stop_viewer`. Call both on the bot's scheduler
  thread, and stop it in `ensure`.
- The pairing secret authorizes the whole world feed and is operator-only. It
  comes from `ROSEGOLD_VIEWER_SECRET`, or is generated and printed only to a
  terminal. Scripts must not read that variable, pass a secret, or connect to the
  viewer. The facade cannot technically stop deliberate code from doing so; this
  is a policy boundary, not a sandbox.
- rosegold-viewer 0.10 renders 26.1 (775), 26.2 (776), 26.3 (777), 26.4
  (778), and 26.4.1 (779). Other versions show as unsupported in the browser.
- The maintainer treats the viewer as a human-only view. Do not read, act on, or
  log what it shows, and do not claim staff approval.

## Changing the shard

- Keep Bot composed from the core with explicit delegation. Review return
  values, nested wrappers, callbacks, exceptions, and event payloads for client
  or world access.
- Add a compile-rejection case to `spec/compile_boundary.py` for each excluded
  API, and a positive case for each supported workflow.
- A new facade surface that touches a viewer or other core feature needs
  compile-rejection cases for what it must not return (see the viewer cases in
  `spec/compile_boundary.py`).
- Check the semantics at the resolved core, not modern core. Read the requirement
  from `shard.yml` and the version from `shard.lock`, then inspect that version's
  source before documenting behavior.
- Keep README, MIGRATION.md, this guide, and the checklist in step with any
  public change.

## Checks

```sh
shards install
crystal spec
python3 spec/compile_boundary.py
crystal tool format --check
```

Local checks, remote CI, controlled-server runs, and live CivMC are separate
evidence. Report which one you ran.
