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
- Do not widen the API, change behavior, or move the core pin in `shard.yml`
  unless the maintainer asked for exactly that.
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
application resolves this repository's core pin (`225f3dd`).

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
  are detached, so read again after each wait. Pair a bounded wait with a check
  for the signal you expect:

  ```crystal
  before = bot.main_hand.damage
  bot.dig(12, log) # unenchanted iron axe on oak, on the ground: 10 ticks plus a short margin
  waited = 0
  while waited < 10 && bot.main_hand.damage == before
    bot.wait_tick
    waited += 1
  end
  wear_cue = bot.main_hand.damage > before
  ```

  The drop arrives with the server's slot update, at least one round trip after
  the hit, so wait a bounded few ticks. It is a server-reported wear cue, not
  proof of a break or of this hold: it shows the tool broke a block with nonzero
  hardness or hit an entity (an axe loses 2 on a hit), and a delayed update from
  an earlier action can land in the window. A missing drop is unconfirmed:
  Unbreaking can skip the damage, creative mode applies none, and the update may
  still be on its way. If the tool breaks, the main hand empties and `damage`
  reads 0, so compare for an increase on the still-selected tool and handle a
  lost tool separately.

  For pickups, compare `bot.inventory.count("oak_log")` before and after, with
  the same kind of bounded loop. A count that has not moved yet may still move.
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
- `move_to` steers x and z only and ignores y. A `Vec3i` means the column center.
  It waits for arrival but can return without arriving: physics paused at the
  call (a pause during the move does not end it), another move replaced it, a manual control grant, or a disconnect. On a narrow walkway,
  move one axis-aligned leg at a time between known cells and check your own
  position after each leg; a diagonal path can step off the edge.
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
- A timeout, a durability change, or a pickup does not show which block broke.
  A durability drop is the fastest wear cue: it arrives with the server's slot
  update, at least one round trip after the hit, and shows the tool broke a
  block with nonzero hardness or hit an entity. It does not prove the current
  hold broke anything, since a delayed earlier update can land in the window. A
  missing drop is unconfirmed (Unbreaking, creative mode, or an update still on
  its way).
  Inventory counts are aggregate and arrive later, after the pickup delay.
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
- rosegold-viewer 0.4 renders only 26.1 (775) and 26.3 (777). Other versions
  show as unsupported in the browser.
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
- Check the semantics at the pinned core, not modern core. Read the pin from
  `shard.yml` and look at that revision's source before documenting behavior.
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
