import pathlib
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parents[1]
CASES = {
    "client": ("bot.client", "undefined method 'client'"),
    "world": ("bot.world", "undefined method 'world'"),
    "block": ("bot.block_at(Rosegold::Vec3i.new(0, 0, 0))", "undefined method 'block_at'"),
    "subscribe": ("bot.subscribe(Rosegold::Event::RawPacket)", "undefined method 'subscribe'"),
    "raw_on": ("bot.on(Rosegold::Event::RawPacket) { |event| }", "not Rosegold::Event::RawPacket.class"),
    "raw_once": ("bot.once(Rosegold::Event::RawPacket) { |event| }", "not Rosegold::Event::RawPacket.class"),
    "raw_wait": ("bot.wait_for(Rosegold::Event::RawPacket)", "not Rosegold::Event::RawPacket.class"),
    "event_registry": ("bot.event_handlers", "undefined method 'event_handlers'"),
    "inventory_client": ("bot.inventory.client", "undefined method 'client'"),
    "inventory_update": ("bot.inventory.update_slot(0, Rosegold::Slot.new, 0_u32)", "undefined method 'update_slot'"),
    "menu_client": ("bot.on(Rosegold::CivMC::ContainerOpened) { |event| event.menu.client }", "undefined method 'client'"),
    "menu_properties": ("bot.on(Rosegold::CivMC::ContainerOpened) { |event| event.menu.properties }", "undefined method 'properties'"),
    "join_return": ("bot.join_game.client", "undefined method 'client'"),
    "join_yield": ("bot.join_game { |connected| connected.client }", "undefined method 'client'"),
    "future_core_method": ("class Rosegold::Bot\n  def new_unrestricted_method\n    client\n  end\nend\nbot.new_unrestricted_method", "undefined method 'new_unrestricted_method'"),
    "block_dig_face_helper": ("Rosegold::CivMC::Bot.auto_face(Rosegold::Vec3i.new(0, 0, 0), bot.eyes)", "protected method 'auto_face'"),
    "block_dig_point_helper": ("Rosegold::CivMC::Bot.dig_point(Rosegold::Vec3i.new(0, 0, 0), nil, bot.eyes)", "protected method 'dig_point'"),
    "block_dig_return": ("bot.dig(5, Rosegold::Vec3i.new(0, 0, 0)).client", "undefined method 'client' for Nil"),
    "block_start_digging_return": ("bot.start_digging(Rosegold::Vec3i.new(0, 0, 0)).client", "undefined method 'client' for Nil"),
    "entities": ("bot.entities", "undefined method 'entities'"),
    "raw_emit": ("bot.emit_event(Rosegold::Event::RawPacket.new(Bytes.empty))", "undefined method 'emit_event'"),
    "raw_off": ("bot.off(Rosegold::Event::RawPacket, UUID.random)", "not Rosegold::Event::RawPacket.class"),
    "raw_action_wait": ("bot.wait_for(Rosegold::Event::RawPacket) { bot.chat(\"hello\") }", "not Rosegold::Event::RawPacket.class"),
    "core_constructor": ("Rosegold::CivMC::Bot.new(Rosegold::Bot.new(\"localhost:25565\"))", "not Rosegold::Bot"),
    "client_constructor": ("Rosegold::CivMC::Bot.new(Rosegold::Client.new(\"localhost:25565\"))", "not Rosegold::Client"),
    "handle_menu_client": ("bot.open_container_handle { |handle| handle.menu.client }", "undefined method 'client'"),
    "handle_menu_properties": ("bot.open_container_handle { |handle| handle.menu.properties }", "undefined method 'properties'"),
    "typed_chest_client": ("bot.open_container_handle { |handle| handle.as_chest.not_nil!.client }", "undefined method 'client'"),
    "typed_enchant_seed": ("bot.open_container_handle { |handle| handle.as_enchantment.not_nil!.properties }", "undefined method 'properties'"),
    "typed_menu_unwrap": ("bot.open_container_handle { |handle| handle.as_furnace.not_nil!.menu }", "undefined method 'menu'"),
    "spectator_return": ("bot.start_spectating.client", "undefined method 'client' for Nil"),
    "viewer_opt_in": ("bot.start_viewer", "undefined method 'start_viewer'"),
    "viewer_host": ("bot.start_viewer.not_nil!.host", "undefined method 'host'", True),
    "viewer_feed": ("bot.start_viewer.not_nil!.feed", "undefined method 'feed'", True),
    "viewer_bot": ("bot.start_viewer.not_nil!.bot", "undefined method 'bot'", True),
    "viewer_client": ("bot.start_viewer.not_nil!.client", "undefined method 'client'", True),
    "viewer_host_accessor": ("bot.viewer", "undefined method 'viewer'", True),
    "viewer_manual_control": ("bot.start_viewer.not_nil!.manual_control", "undefined method 'manual_control'", True),
    "viewer_secret_return": ("bot.start_viewer.not_nil!.secret", "undefined method 'secret' for String", True),
    "viewer_secret_argument": ("bot.start_viewer(secret: \"0\" * 64)", "no parameter named 'secret'", True),
    "viewer_pairing_type": ("Rosegold::CivMC::ViewerPairing", "undefined constant Rosegold::CivMC::ViewerPairing", True),
    "offline_client": ("Rosegold::CivMC::Bot.new(\"localhost:25565\", offline: \"x\").client", "undefined method 'client'"),
    "offline_identity": ("Rosegold::CivMC::Bot.new(\"localhost:25565\", offline: \"x\").offline", "undefined method 'offline'"),
    "keys_client": ("bot.keys.client", "undefined method 'client'"),
    "gamemode": ("bot.gamemode", "undefined method 'gamemode'"),
    "break_estimate_return": ("bot.estimated_break_ticks(\"stone\").client", "undefined method 'client' for Int32"),
    "break_estimate_mining_context": ("bot.mining_context", "undefined method 'mining_context'"),
    "break_estimate_dimension": ("bot.dimension", "undefined method 'dimension'"),
    "break_estimate_core_buffer": ("bot.estimated_break_ticks(\"stone\", buffer_ticks: 0, client: bot)", "no parameter named 'client'"),
    "dig_until_wear_return": ("bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), cap_ticks: 5).client", "undefined method 'client' for Rosegold::CivMC::DigCue"),
    "place_until_used_return": ("bot.place_until_used(Rosegold::Vec3i.new(0, 0, 0)).client", "undefined method 'client' for Rosegold::CivMC::PlaceCue"),
    "place_cue_helper": ("Rosegold::CivMC::Bot.place_cue(false, bot.main_hand, nil, 1_u32)", "protected method 'place_cue'"),
    "move_to_cell_return": ("bot.move_to_cell(1, 2).client", "undefined method 'client' for Bool"),
    "move_to_cell_helper": ("Rosegold::CivMC::Bot.cell_arrival?(bot.feet, bot.feet, 0, 0, 0.1)", "protected method 'cell_arrival?'"),
    "dig_hold_ticks_helper": ("Rosegold::CivMC::Bot.hold_ticks(1, nil)", "protected method 'hold_ticks'"),
    "dig_tool_identity_helper": ("Rosegold::CivMC::Bot.tool_identity(bot.main_hand)", "protected method 'tool_identity'"),
    "block_pick": ("bot.pick_item_from_block(Rosegold::Vec3i.new(0, 0, 0))", "undefined method 'pick_item_from_block'"),
    "pick_block_returns_nil": ("bot.pick_block.client", "undefined method 'client' for Nil"),
    "selection_predicate_client": ("bot.inventory.pick(->(slot : Rosegold::Slot) { slot.client; true })", "undefined method 'client' for Rosegold::Slot"),
    "enchant_predicate_client": ("bot.enchant(->(slot : Rosegold::Slot) { slot.client; true }, option: 2)", "undefined method 'client' for Rosegold::Slot"),
}


def compile_source(source, viewer=False):
    requires = 'require "./src/rosegold-civmc"\n'
    if viewer:
        requires += 'require "./src/rosegold-civmc/viewer"\n'
    with tempfile.NamedTemporaryFile(mode="w", suffix=".cr", dir=ROOT, delete=False) as fixture:
        fixture.write(f'{requires}bot = Rosegold::CivMC::Bot.new("localhost:25565")\n{source}\n')
        path = pathlib.Path(fixture.name)
    try:
        return subprocess.run(["crystal", "build", "--no-codegen", "--no-color", str(path)], cwd=ROOT, capture_output=True, text=True)
    finally:
        path.unlink()


baseline = compile_source('''
bot.on(Rosegold::Event::HealthChanged) { |event| puts event.health }
bot.start_using_hand(:main_hand)
bot.use_hand(hand: :off_hand)
bot.place_block_against(Rosegold::Vec3i.new(0, 0, 0), :top)
bot.place_block_against(Rosegold::Vec3i.new(0, 0, 0))
bot.dig(5, Rosegold::Vec3i.new(0, 0, 0))
bot.dig(5, Rosegold::Vec3i.new(0, 0, 0), :top)
bot.dig(5, Rosegold::Vec3i.new(0, 0, 0), BlockFace::North)
bot.dig(5, Rosegold::Vec3i.new(0, 0, 0), nil)
bot.dig(5, Rosegold::Vec3d.new(0.5, 0.5, 0.5))
bot.dig(5, nil)
bot.dig(5)
ticks : Int32 = bot.estimated_break_ticks("oak_log") + 1
bot.dig(ticks, Rosegold::Vec3i.new(0, 0, 0), BlockFace::East)
bot.estimated_break_ticks("oak_log", buffer_ticks: 2, on_ground: false, submerged: true, creative: false)
bot.start_digging(Rosegold::Vec3i.new(0, 0, 0))
bot.start_digging(Rosegold::Vec3i.new(0, 0, 0), :east)
bot.start_digging(Rosegold::Vec3i.new(0, 0, 0), nil)
bot.start_digging(nil)
bot.start_digging
cue : Rosegold::CivMC::DigCue = bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), BlockFace::East, block_name: "oak_log", cap_ticks: 12, late_ticks: 4)
bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "oak_log")
bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "oak_log", on_ground: false, submerged: true)
placed : Rosegold::CivMC::PlaceCue = bot.place_until_used(Rosegold::Vec3i.new(0, 0, 0), BlockFace::Top, window_ticks: 10)
bot.place_until_used(Rosegold::Vec3i.new(0, 0, 0))
arrived : Bool = bot.move_to_cell(1, 2, 30, 0.2)
bot.keys.press(:forward)
bot.keys.release(:forward)
bot.keys.state = :forward
bot.keys.pressed?(:forward)
bot.raise_level_with("emerald", 30)
bot.elevator(10)
bot.open_container_handle { |handle| handle.as_chest.try(&.contents) }
bot.enchant("diamond_pickaxe", option: 2)
bot.enchant(option: 2) { |slot| slot.name == "diamond_pickaxe" }
bot.enchant(->(slot : Rosegold::Slot) { slot.name == "diamond_pickaxe" }, option: 2)
bot.pick_block
bot.pick_block(true)
bot.pick_block(Rosegold::Look.new(0_f32, 0_f32), include_data: true)
bot.pick_block(90, 10.5)
bot.pick_block(90, 10.5, true)
bot.pick_block(Rosegold::Vec3i.new(0, 0, 0))
bot.pick_block(Rosegold::Vec3i.new(0, 0, 0), true)
bot.start_spectating
bot.stop_spectating
Rosegold::CivMC::Bot.new("localhost:25565", offline: "Player_1")
Rosegold::CivMC::Bot.join_game("localhost:25565", offline: "Player_1")
Rosegold::CivMC::Bot.join_game("localhost:25565", 100, offline: nil)
class LegacyBot < Rosegold::CivMC::Bot
  def initialize(address : String)
    super(address)
  end
end
LegacyBot.join_game("localhost:25565")
''')
if baseline.returncode:
    raise SystemExit(baseline.stdout + baseline.stderr)
print("PASS permitted workflows")
viewer_baseline = compile_source('''
url : String? = bot.start_viewer(port: 8080, textures: :ocd)
url = bot.start_viewer
puts url
bot.stop_viewer
''', viewer=True)
if viewer_baseline.returncode:
    raise SystemExit(viewer_baseline.stdout + viewer_baseline.stderr)
print("PASS permitted viewer workflow")
if "--positive-only" in sys.argv:
    raise SystemExit(0)
for name, (source, diagnostic, *viewer) in CASES.items():
    result = compile_source(source, bool(viewer and viewer[0]))
    output = result.stdout + result.stderr
    if result.returncode == 0 or diagnostic not in output:
        raise SystemExit(f"{name}: expected rejection containing {diagnostic!r}\n{output}")
    print(f"PASS {name}")
