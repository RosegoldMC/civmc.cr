require "spec"
require "../src/rosegold-civmc"

class Rosegold::CivMC::Bot
  def self.test_cell_arrival?(start, feet, x, z, tolerance)
    cell_arrival?(start, feet, x, z, tolerance)
  end

  def self.test_hold_ticks(estimate, cap_ticks)
    hold_ticks(estimate, cap_ticks)
  end

  def self.test_stale_wear?(staged, held, estimate)
    stale_wear?(staged, held, estimate)
  end

  def self.test_tool_identity(slot)
    tool_identity(slot)
  end

  def self.test_place_cue(selection_changed, held, identity, previous_count)
    place_cue(selection_changed, held, identity, previous_count)
  end
end

private def pickaxe(damage : UInt32, repair_cost : UInt32 = 0_u32)
  components = Hash(String, Rosegold::DataComponent).new
  components["damage"] = Rosegold::DataComponents::Damage.new(damage)
  components["repair_cost"] = Rosegold::DataComponents::RepairCost.new(repair_cost)
  Rosegold::Slot.new(1_u32, 800_u32, components)
end

describe "dig_until_wear" do
  it "needs a cap or a block name" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError) { bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0)) }
  end

  it "rejects negative late_ticks" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError) { bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), cap_ticks: 5, late_ticks: -1) }
  end

  it "rejects a nonpositive cap before pressing" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError) { bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), cap_ticks: 0) }
    expect_raises(ArgumentError) { bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "stone", cap_ticks: -1) }
  end

  it "does not dig an unbreakable named block even with a cap" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "bedrock", cap_ticks: 5).should eq(Rosegold::CivMC::DigCue::NotDiggable)
    bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "bedrock", on_ground: false, submerged: true).should eq(Rosegold::CivMC::DigCue::NotDiggable)
  end

  it "does not dig an unbreakable block" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), block_name: "bedrock").should eq(Rosegold::CivMC::DigCue::NotDiggable)
  end

  it "reports no tool for an empty hand" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    bot.dig_until_wear(Rosegold::Vec3i.new(0, 0, 0), cap_ticks: 5).should eq(Rosegold::CivMC::DigCue::NoTool)
  end
end

describe "dig_until_wear hold length" do
  it "taps an instant break for one tick without a cap" do
    Rosegold::CivMC::Bot.test_hold_ticks(1, nil).should eq(1)
  end

  it "lets an explicit cap override the tap" do
    Rosegold::CivMC::Bot.test_hold_ticks(1, 20).should eq(20)
  end

  it "uses the cap, or the estimate plus 8" do
    Rosegold::CivMC::Bot.test_hold_ticks(10, nil).should eq(18)
    Rosegold::CivMC::Bot.test_hold_ticks(10, 4).should eq(4)
    Rosegold::CivMC::Bot.test_hold_ticks(nil, 7).should eq(7)
  end
end

describe "dig_until_wear late wear from an earlier action" do
  it "folds early wear while a named target is still staged" do
    Rosegold::CivMC::Bot.test_stale_wear?(true, 1, 10).should be_true
  end

  it "counts wear at or after the estimated break tick" do
    Rosegold::CivMC::Bot.test_stale_wear?(true, 10, 10).should be_false
    Rosegold::CivMC::Bot.test_stale_wear?(true, 11, 10).should be_false
  end

  it "counts wear during a cap-only hold" do
    Rosegold::CivMC::Bot.test_stale_wear?(true, 1, nil).should be_false
  end

  it "counts wear from an instant break even if the cell is still staged" do
    Rosegold::CivMC::Bot.test_stale_wear?(true, 1, 1).should be_false
  end

  it "counts wear when the core no longer stages the target" do
    Rosegold::CivMC::Bot.test_stale_wear?(false, 1, 10).should be_false
  end
end

describe "dig_until_wear tool identity" do
  it "ignores damage and sees other component changes" do
    identity = Rosegold::CivMC::Bot.test_tool_identity(pickaxe(3_u32))
    Rosegold::CivMC::Bot.test_tool_identity(pickaxe(9_u32)).should eq(identity)
    Rosegold::CivMC::Bot.test_tool_identity(pickaxe(3_u32, 1_u32)).should_not eq(identity)
  end
end

describe "move_to_cell arrival" do
  start = Rosegold::Vec3d.new(0.5, 64.0, 0.5)

  it "measures horizontal distance to the column center" do
    Rosegold::CivMC::Bot.test_cell_arrival?(start, Rosegold::Vec3d.new(3.57, 64.0, 2.57), 3, 2, 0.1).should be_true
    Rosegold::CivMC::Bot.test_cell_arrival?(start, Rosegold::Vec3d.new(3.58, 64.0, 2.58), 3, 2, 0.1).should be_false
  end

  it "ignores height within half a block of the start" do
    Rosegold::CivMC::Bot.test_cell_arrival?(start, Rosegold::Vec3d.new(3.5, 63.5, 2.5), 3, 2, 0.1).should be_true
    Rosegold::CivMC::Bot.test_cell_arrival?(start, Rosegold::Vec3d.new(3.5, 65.0, 2.5), 3, 2, 0.1).should be_true
  end

  it "rejects a fall into the column" do
    Rosegold::CivMC::Bot.test_cell_arrival?(start, Rosegold::Vec3d.new(3.5, 63.4, 2.5), 3, 2, 0.1).should be_false
  end
end

private def stack(count : UInt32, item_id : UInt32 = 5_u32)
  Rosegold::Slot.new(count, item_id, Hash(String, Rosegold::DataComponent).new)
end

private class PlacementBot < Rosegold::CivMC::Bot
  getter main_hand : Rosegold::Slot
  getter hotbar_selection = 1_u32
  getter placements = 0
  getter tick_waits = 0

  def initialize(@main_hand : Rosegold::Slot, @after_aim : Rosegold::Slot, @samples : Array(Rosegold::Slot),
                 @slot_after_aim : UInt32 = 1_u32, @connected_after_aim : Bool = true)
    super("localhost:25565")
  end

  def place_block_against(block : Rosegold::Vec3i, face : ::BlockFace) : Nil
    @placements += 1
    @main_hand = @after_aim
    @hotbar_selection = @slot_after_aim
    @connected = @connected_after_aim
  end

  def wait_tick : Nil
    @main_hand = @samples[@tick_waits]
    @tick_waits += 1
  end

  @connected = true

  def connected?
    @connected
  end
end

describe "place_until_used" do
  origin = Rosegold::Vec3i.new(0, 0, 0)

  it "needs a positive window" do
    bot = Rosegold::CivMC::Bot.new("localhost:25565")
    expect_raises(ArgumentError) { bot.place_until_used(origin, window_ticks: 0) }
    expect_raises(ArgumentError) { bot.place_until_used(origin, window_ticks: -1) }
  end

  it "does not count a drop during the aim" do
    bot = PlacementBot.new(stack(4_u32), stack(3_u32), [stack(3_u32)])
    bot.place_until_used(origin, window_ticks: 1).should eq(Rosegold::CivMC::PlaceCue::Unconfirmed)
    bot.placements.should eq(1)
  end

  it "reports a changed slot or item after aiming without waiting for another tick" do
    changed_slot = PlacementBot.new(stack(4_u32), stack(4_u32), [] of Rosegold::Slot, slot_after_aim: 2_u32)
    changed_item = PlacementBot.new(stack(4_u32), stack(4_u32, 9_u32), [] of Rosegold::Slot)
    [changed_slot, changed_item].each do |bot|
      bot.place_until_used(origin).should eq(Rosegold::CivMC::PlaceCue::ItemChanged)
      bot.placements.should eq(1)
      bot.tick_waits.should eq(0)
    end
  end

  it "reports a disconnect during the aim before an item change" do
    bot = PlacementBot.new(stack(4_u32), stack(4_u32), [] of Rosegold::Slot, slot_after_aim: 2_u32, connected_after_aim: false)
    bot.place_until_used(origin).should eq(Rosegold::CivMC::PlaceCue::Disconnected)
    bot.tick_waits.should eq(0)
  end

  it "counts a drop from the previous sample even above the starting count" do
    bot = PlacementBot.new(stack(4_u32), stack(4_u32), [stack(6_u32), stack(5_u32)])
    bot.place_until_used(origin, window_ticks: 2).should eq(Rosegold::CivMC::PlaceCue::Used)
    bot.placements.should eq(1)
    bot.tick_waits.should eq(2)
  end

  it "does not report use for a pickup alone" do
    bot = PlacementBot.new(stack(4_u32), stack(4_u32), [stack(6_u32), stack(6_u32)])
    bot.place_until_used(origin, window_ticks: 2).should eq(Rosegold::CivMC::PlaceCue::Unconfirmed)
  end

  describe "cue" do
    held = stack(4_u32)
    identity = Rosegold::CivMC::Bot.test_tool_identity(held)
    cue = ->(changed : Bool, now : Rosegold::Slot) { Rosegold::CivMC::Bot.test_place_cue(changed, now, identity, 4_u32) }

    it "waits while the count is unchanged" do
      cue.call(false, stack(4_u32)).should be_nil
    end

    it "reports use when the count drops" do
      cue.call(false, stack(3_u32)).should eq(Rosegold::CivMC::PlaceCue::Used)
    end

    it "counts an emptied slot as use" do
      cue.call(false, Rosegold::Slot.new).should eq(Rosegold::CivMC::PlaceCue::Used)
    end

    it "reports a changed item or slot" do
      cue.call(false, stack(3_u32, 9_u32)).should eq(Rosegold::CivMC::PlaceCue::ItemChanged)
      cue.call(true, stack(3_u32)).should eq(Rosegold::CivMC::PlaceCue::ItemChanged)
    end
  end
end
