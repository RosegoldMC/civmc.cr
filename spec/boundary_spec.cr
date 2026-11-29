require "spec"
require "../src/rosegold-civmc"

class Rosegold::CivMC::Bot
  def test_client
    @bot.client
  end

  def test_core
    @bot
  end
end

class Rosegold::Client
  def test_dimension
    dimension
  end
end

class Rosegold::CivMC::Bot
  def self.test_auto_face(block, eye)
    auto_face(block, eye)
  end

  def self.test_dig_point(block, face, eye)
    dig_point(block, face, eye)
  end
end

describe Rosegold::CivMC::Bot do
  it "aims block digs at the side of a trunk facing a bot beside it" do
    eye = Rosegold::Vec3d.new(11.5, 65.62, -2.5)
    (64..67).each do |y|
      Rosegold::CivMC::Bot.test_auto_face(Rosegold::Vec3i.new(10, y, -3), eye).should eq(BlockFace::East)
    end
    Rosegold::CivMC::Bot.test_dig_point(Rosegold::Vec3i.new(10, 64, -3), nil, eye).should eq(Rosegold::Vec3d.new(11.0, 64.5, -2.5))
    Rosegold::CivMC::Bot.test_auto_face(Rosegold::Vec3i.new(10, 64, -3), Rosegold::Vec3d.new(10.5, 65.62, -0.5)).should eq(BlockFace::South)
    Rosegold::CivMC::Bot.test_auto_face(Rosegold::Vec3i.new(10, 64, -3), Rosegold::Vec3d.new(8.5, 65.62, -2.5)).should eq(BlockFace::West)
    Rosegold::CivMC::Bot.test_auto_face(Rosegold::Vec3i.new(10, 64, -3), Rosegold::Vec3d.new(10.5, 65.62, -4.5)).should eq(BlockFace::North)
  end

  it "aims block digs at top or bottom only when the eye is within the footprint" do
    block = Rosegold::Vec3i.new(10, 66, -3)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(10.5, 65.62, -2.5)).should eq(BlockFace::Bottom)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(10.2, 69.0, -2.8)).should eq(BlockFace::Top)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(10.5, 66.5, -2.5)).should eq(BlockFace::Top)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(11.0, 69.0, -2.5)).should eq(BlockFace::East)
    Rosegold::CivMC::Bot.test_dig_point(block, nil, Rosegold::Vec3d.new(10.5, 65.62, -2.5)).should eq(Rosegold::Vec3d.new(10.5, 66.0, -2.5))
  end

  it "breaks block dig axis ties toward x and follows the larger offset" do
    block = Rosegold::Vec3i.new(10, 64, -3)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(11.5, 65.62, -1.5)).should eq(BlockFace::East)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(9.5, 63.0, -3.5)).should eq(BlockFace::West)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(11.5, 65.62, -1.49)).should eq(BlockFace::South)
    Rosegold::CivMC::Bot.test_auto_face(block, Rosegold::Vec3d.new(11.51, 65.62, -1.5)).should eq(BlockFace::East)
  end

  it "aims block digs at an explicit face regardless of the eye" do
    block = Rosegold::Vec3i.new(10, 64, -3)
    eye = Rosegold::Vec3d.new(11.5, 65.62, -2.5)
    Rosegold::CivMC::Bot.test_dig_point(block, BlockFace::Top, eye).should eq(Rosegold::Vec3d.new(10.5, 65.0, -2.5))
    Rosegold::CivMC::Bot.test_dig_point(block, BlockFace::North, eye).should eq(Rosegold::Vec3d.new(10.5, 64.5, -3.0))
    Rosegold::CivMC::Bot.test_dig_point(block, BlockFace::West, eye).should eq(Rosegold::Vec3d.new(10.0, 64.5, -2.5))
  end

  it "aims block digs at the center when the eye sits on the face point" do
    block = Rosegold::Vec3i.new(10, 64, -3)
    center = Rosegold::Vec3d.new(10.5, 64.5, -2.5)
    Rosegold::CivMC::Bot.test_dig_point(block, nil, Rosegold::Vec3d.new(10.5, 65.0, -2.5)).should eq(center)
    Rosegold::CivMC::Bot.test_dig_point(block, nil, Rosegold::Vec3d.new(11.0, 64.5, -2.5)).should eq(center)
    Rosegold::CivMC::Bot.test_dig_point(block, BlockFace::South, Rosegold::Vec3d.new(10.5, 64.5, -2.0 + 1e-7)).should eq(center)
    Rosegold::CivMC::Bot.test_dig_point(block, BlockFace::South, Rosegold::Vec3d.new(10.5, 64.5, -1.9)).should eq(Rosegold::Vec3d.new(10.5, 64.5, -2.0))
  end

  it "keeps the default server when no override is supplied" do
    bot = Rosegold::CivMC::Bot.new
    bot.host.should eq("play.civmc.net")
    bot.port.should eq(25565)
  end

  it "delivers permitted events and removes one-shot subscriptions" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    health = [] of Float32
    bot.once(Rosegold::Event::HealthChanged) { |event| health << event.health }
    bot.test_client.emit_event(Rosegold::Event::HealthChanged.new(20_f32, 18_f32, 20_u32, 5_f32))
    bot.test_client.emit_event(Rosegold::Event::HealthChanged.new(18_f32, 16_f32, 20_u32, 5_f32))
    health.should eq([18_f32])
  end

  it "returns permitted events from an action-triggered wait" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    event = bot.wait_for(Rosegold::Event::ExperienceChanged) do
      bot.test_client.emit_event(Rosegold::Event::ExperienceChanged.new(1_u32, 2_u32, 7_u32, 16_u32, 0_f32, 0_f32))
    end
    event.experience_level.should eq(2_u32)
  end

  it "isolates slot-event handlers from server-synchronized inventory" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    slot = Rosegold::WindowSlot.new(36, Rosegold::Slot.new(2_u32, 1_u32))
    bot.test_client.inventory_menu[36] = slot
    bot.on(Rosegold::Clientbound::SetSlot) { |event| event.slot.count = 99_u32 }
    bot.test_client.emit_event(Rosegold::Clientbound::SetSlot.new(0_i8, 1_u32, slot))
    bot.test_client.inventory_menu[36].count.should eq(2_u32)
  end

  it "wraps menus received through container-open observations" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    chest = Rosegold::ChestMenu.new(bot.test_client, 1_u8, Rosegold::Chat.new("Chest"), 3)
    received = nil.as(Rosegold::CivMC::Menu?)
    bot.on(Rosegold::CivMC::ContainerOpened) { |event| received = event.menu }
    bot.test_client.emit_event(Rosegold::Event::ContainerOpened.new(2_u32, "Chest", chest))
    received.should be_a(Rosegold::CivMC::Menu)
  end

  it "detaches nested item components in container-content observations" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    components = {"damage" => Rosegold::DataComponents::Damage.new(4_u32).as(Rosegold::DataComponent)}
    slot = Rosegold::WindowSlot.new(36, Rosegold::Slot.new(2_u32, 1_u32, components))
    bot.test_client.inventory_menu[36] = slot
    bot.on(Rosegold::Clientbound::SetContainerContent) do |event|
      event.slots.first.components_to_add.clear
    end
    packet = Rosegold::Clientbound::SetContainerContent.new(0_u32, 1_u32, [slot], Rosegold::WindowSlot.new(-1, Rosegold::Slot.new))
    bot.test_client.emit_event(packet)
    bot.test_client.inventory_menu[36].components_to_add.has_key?("damage").should be_true
  end

  it "reports disconnected helper calls without exposing client state" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.raise_level_with("emerald", 30).reason.disconnected?.should be_true
    expect_raises(Rosegold::CivCommon::MovementError) { bot.elevator(10) }
  end

  it "detaches boss-bar titles from both state reads and events" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    uuid = UUID.random
    title = Rosegold::TextComponent.new("Server title")
    title.extra = [Rosegold::TextComponent.new(" detail")]
    event = Rosegold::Clientbound::BossEvent.add(uuid, title, 1_f32, :blue, :none)
    bot.test_client.apply_boss_event(event)
    bot.on(Rosegold::Clientbound::BossEvent) do |observed|
      if text = observed.title
        text.text = "Changed event"
        text.extra.try(&.first.text = "Changed detail")
      end
    end
    bot.test_client.emit_event(event)
    bot.boss_bar_states.first.title.text = "Changed snapshot"
    bot.boss_bar_states.first.title.extra.try(&.first.text = "Changed snapshot detail")
    bot.test_client.boss_bar_states.first.title.to_s.should eq("Server title detail")
  end

  it "detaches tab-list display names from reads and join events" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    uuid = UUID.random
    entry = Rosegold::PlayerList::Entry.new(uuid, "test")
    entry.display_name = Rosegold::TextComponent.new("Server display name")
    bot.test_client.player_list[uuid] = entry
    bot.on(Rosegold::Event::PlayerJoined) do |observed|
      observed.display_name.try(&.text = "Changed event")
    end
    bot.test_client.emit_event(Rosegold::Event::PlayerJoined.new(entry))
    bot.tab_list.first.display_name.try(&.text = "Changed snapshot")
    entry.display_name.try(&.text).should eq("Server display name")
  end

  it "detaches player chat signatures and rich text" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    signature = Bytes.new(256, 7_u8)
    previous = Bytes.new(256, 8_u8)
    mask = Bytes.new(8, 9_u8)
    content = Rosegold::TextComponent.new("Server content")
    name = Rosegold::TextComponent.new("Server sender")
    target = Rosegold::TextComponent.new("Server target")
    event = Rosegold::Clientbound::PlayerChatMessage.new(0_u32, UUID.random, 0_u32,
      signature, "hello", 0_i64, 0_i64, [previous], content, 2_u32, mask, 0_u32, name, target)
    bot.on(Rosegold::Clientbound::PlayerChatMessage) do |observed|
      observed.signature.try(&.fill(0_u8))
      observed.previous_messages.first.fill(0_u8)
      observed.filter_mask.try(&.fill(0_u8))
      observed.unsigned_content.try(&.text = "Changed content")
      observed.network_name.text = "Changed sender"
      observed.network_target_name.try(&.text = "Changed target")
    end
    bot.test_client.emit_event(event)
    signature[0].should eq(7_u8)
    previous[0].should eq(8_u8)
    mask[0].should eq(9_u8)
    content.text.should eq("Server content")
    name.text.should eq("Server sender")
    target.text.should eq("Server target")
  end

  it "detaches system and disguised chat components" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    message = Rosegold::TextComponent.new("Server message")
    sender = Rosegold::TextComponent.new("Server sender")
    target = Rosegold::TextComponent.new("Server target")
    bot.on(Rosegold::Clientbound::SystemChatMessage) { |event| event.message.text = "Changed system" }
    bot.on(Rosegold::Clientbound::DisguisedChatMessage) do |event|
      event.message.text = "Changed disguised"
      event.sender_name.text = "Changed sender"
      event.target_name.try(&.text = "Changed target")
    end
    bot.test_client.emit_event(Rosegold::Clientbound::SystemChatMessage.new(message))
    bot.test_client.emit_event(Rosegold::Clientbound::DisguisedChatMessage.new(message, 0_u32, sender, target))
    message.text.should eq("Server message")
    sender.text.should eq("Server sender")
    target.text.should eq("Server target")
  end
end

describe "Rosegold::CivMC::Bot#estimated_break_ticks" do
  mcdata = Rosegold::MCData.default
  item_id = ->(name : String) { mcdata.items.find! { |item| item.name == name }.id }
  block = ->(name : String) { mcdata.blocks.find! { |entry| entry.id_str == name } }

  it "matches core break time for an unenchanted iron axe on the ground and by hand" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.player.on_ground = true
    log = block.call("oak_log")

    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new(1_u32, item_id.call("iron_axe")))
    held = log.break_time(client.inventory_menu.main_hand, client.player)
    held.should eq(10)
    bot.estimated_break_ticks("oak_log").should eq(held)
    bot.estimated_break_ticks("oak_log", buffer_ticks: 3).should eq(held + 3)

    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    bare = log.break_time(Rosegold::Slot.new, client.player)
    bot.estimated_break_ticks("oak_log").should eq(bare)
  end

  it "takes submerged and creative from the caller" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.test_client.player.on_ground = true
    bot.test_client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    dry = bot.estimated_break_ticks("oak_log")
    bot.estimated_break_ticks("oak_log", submerged: true).should be > dry
    bot.estimated_break_ticks("oak_log", creative: true).should eq(0)
  end

  it "raises ArgumentError for an unknown block" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError, /Unknown block name/) { bot.estimated_break_ticks("not_a_block") }
  end

  it "raises ArgumentError for a negative buffer" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError, /buffer_ticks/) { bot.estimated_break_ticks("dirt", buffer_ticks: -1) }
  end

  it "ignores server mining attributes on the live player" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.player.on_ground = true
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new(1_u32, item_id.call("iron_axe")))
    log = block.call("oak_log")
    dry = bot.estimated_break_ticks("oak_log")
    wet = bot.estimated_break_ticks("oak_log", submerged: true)
    modern = Rosegold::Client.protocol_version >= 776_u32
    client.player.apply_attribute_snapshots([
      Rosegold::AttributeSnapshot.new(modern ? 7_u32 : 5_u32, 4.0),
      Rosegold::AttributeSnapshot.new(modern ? 24_u32 : 20_u32, 50.0),
      Rosegold::AttributeSnapshot.new(modern ? 34_u32 : 29_u32, 1.0),
    ])
    log.break_time(client.inventory_menu.main_hand, client.player).should be < dry
    log.break_time(client.inventory_menu.main_hand, client.player, submerged: true).should be < wet
    bot.estimated_break_ticks("oak_log").should eq(dry)
    bot.estimated_break_ticks("oak_log", submerged: true).should eq(wet)
  end

  it "takes on_ground from the caller, not the physics flag" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    client.player.on_ground = false
    grounded = bot.estimated_break_ticks("dirt")
    grounded.should eq(15)
    client.player.on_ground = true
    bot.estimated_break_ticks("dirt").should eq(grounded)
    bot.estimated_break_ticks("dirt", on_ground: false).should eq(grounded * 5)
  end

  it "applies the bot's own status effects" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    client.player.effects << Rosegold::EntityEffect.new(id: 2, amplifier: 1, duration: 1_000_000, flags: 0)
    bot.estimated_break_ticks("dirt").should eq(11)
  end

  it "does not look at the water around the bot's eyes" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.player.on_ground = true
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    dry = bot.estimated_break_ticks("oak_log")

    dimension = client.test_dimension
    data = Minecraft::IO::Memory.new
    (dimension.world_height >> 4).times { Rosegold::Section.empty.write(data) }
    dimension.load_chunk(Rosegold::Chunk.new(0, 0, Minecraft::IO::Memory.new(data.to_slice), dimension))
    dimension.set_block_state(client.player.eyes.block, mcdata.block_state_names.index!("water[level=0]").to_u16)

    bot.test_core.estimated_break_ticks("oak_log", buffer_ticks: 0).should be > dry
    bot.estimated_break_ticks("oak_log").should eq(dry)
  end

  it "uses the server's block tags" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new(1_u32, item_id.call("iron_axe")))
    log_id = mcdata.blocks.index! { |entry| entry.id_str == "oak_log" }.to_u32
    tags = ->(entries : Array(UInt32)) do
      Rosegold::Clientbound::UpdateTags.new([{type: "minecraft:block", tags: [{name: "minecraft:mineable/axe", entries: entries}]}])
    end

    client.tags = tags.call([log_id])
    bot.estimated_break_ticks("oak_log").should eq(10)
    client.tags = tags.call([] of UInt32)
    bot.estimated_break_ticks("oak_log").should eq(60)
  end

  it "uses Aqua Affinity on the bot's own helmet when submerged" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    client = bot.test_client
    client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    dry = bot.estimated_break_ticks("oak_log")
    bot.estimated_break_ticks("oak_log", submerged: true).should eq(dry * 5)

    aqua_id = mcdata.enchantments.find! { |enchantment| enchantment.name == "aqua_affinity" }.id
    components = {"enchantments" => Rosegold::DataComponents::Enchantments.new({aqua_id => 1_u32})} of String => Rosegold::DataComponent
    helmet = Rosegold::Slot.new(1_u32, item_id.call("iron_helmet"), components)
    client.inventory_menu[5] = Rosegold::WindowSlot.new(5, helmet)
    bot.estimated_break_ticks("oak_log", submerged: true).should eq(dry)
  end

  it "returns 0 without the buffer when there is no timed hold" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.test_client.inventory_menu[36] = Rosegold::WindowSlot.new(36, Rosegold::Slot.new)
    bot.estimated_break_ticks("bedrock", buffer_ticks: 5).should eq(0)
    bot.estimated_break_ticks("oak_log", buffer_ticks: 5, creative: true).should eq(0)
    bot.estimated_break_ticks("short_grass", buffer_ticks: 5).should eq(6)
  end
end
