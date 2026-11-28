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
- For mining, aim at a configured point, then use held `start_digging`, check
  allowed state, and `stop_digging` in `ensure`. A simple bounded `dig(ticks)` is
  fine. `estimated_break_ticks` is not exposed. A timeout, a durability change,
  or a pickup does not show which block broke.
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
