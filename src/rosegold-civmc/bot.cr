module Rosegold::CivMC
  # Outcome of `Bot#dig_until_wear`. `Worn` is a wear cue, not proof of a break.
  enum DigCue
    Worn
    Unconfirmed
    NotDiggable
    NoTool
    ToolChanged
    Disconnected
  end

  # Outcome of `Bot#place_until_used`. `Used` means the held stack shrank; it
  # does not prove this call placed a block.
  enum PlaceCue
    Used
    Unconfirmed
    NothingHeld
    ItemChanged
    Disconnected
  end

  VERSION         = "0.4.2"
  DEFAULT_ADDRESS = "play.civmc.net:25565"

  # Container observations carry a restricted handle rather than the core menu.
  class ContainerOpened < Rosegold::Event
    getter window_type : UInt32
    getter title : String
    getter menu : Menu

    def initialize(@window_type, @title, @menu); end
  end

  # CivMC scripting entrypoint. Only explicitly reviewed operations are exposed.
  class Bot
    include Rosegold::CivCommon::Helpers

    @bot : Rosegold::Bot
    @events = Rosegold::EventEmitter.new
    @spectator : Rosegold::SpectateServer?
    getter inventory : Inventory
    getter keys : MovementKeys

    # An address override changes the destination, never the API policy.
    # *offline* is a username for a server running `online-mode=false`, such as
    # a local test server. It skips Microsoft authentication, so a server that
    # authenticates players rejects it.
    def initialize(address : String = DEFAULT_ADDRESS, offline : String? = nil)
      identity = offline.try { |name| {uuid: Bot.offline_uuid(name).to_s, username: name} }
      @bot = Rosegold::Bot.new(Rosegold::Client.new(address, offline: identity))
      @inventory = Inventory.new(@bot.inventory)
      @keys = MovementKeys.new(@bot.keys)
      forward_events
    end

    # Java's `UUID.nameUUIDFromBytes("OfflinePlayer:" + name)`, the UUID an
    # offline-mode server assigns to *name*.
    def self.offline_uuid(name : String) : UUID
      unless name.matches?(/\A[A-Za-z0-9_]{1,16}\z/)
        raise ArgumentError.new("Offline username must be 1 to 16 letters, digits, or underscores")
      end
      digest = OpenSSL::Digest.new("MD5")
      digest << "OfflinePlayer:#{name}"
      UUID.new(digest.final, variant: UUID::Variant::RFC4122, version: UUID::Version::V3)
    end

    private def copy_event(event : Rosegold::Event)
      event
    end

    private def copy_event(event : Rosegold::Clientbound::SetSlot)
      Rosegold::Clientbound::SetSlot.new(event.window_id, event.state_id, InventorySnapshot.copy(event.slot))
    end

    private def copy_event(event : Rosegold::Clientbound::SetContainerContent)
      Rosegold::Clientbound::SetContainerContent.new(event.window_id, event.state_id,
        event.slots.map { |slot| InventorySnapshot.copy(slot) }, InventorySnapshot.copy(event.cursor))
    end

    private def copy_text(text : Rosegold::TextComponent)
      io = Minecraft::IO::Memory.new
      text.write(io)
      io.rewind
      Rosegold::TextComponent.read(io)
    end

    private def copy_entry(entry : Rosegold::PlayerList::Entry)
      Rosegold::PlayerList::Entry.new(entry.uuid, entry.name, entry.properties.dup,
        entry.gamemode, entry.ping, entry.display_name.try { |text| copy_text(text) })
    end

    {% for type in [Rosegold::Clientbound::SystemChatMessage,
                    Rosegold::Clientbound::DisguisedChatMessage,
                    Rosegold::Clientbound::BossEvent] %}
      private def copy_event(event : {{type}})
        io = Minecraft::IO::Memory.new(event.write)
        io.read_var_int
        {{type}}.read(io)
      end
    {% end %}

    private def copy_event(event : Rosegold::Clientbound::PlayerChatMessage)
      Rosegold::Clientbound::PlayerChatMessage.new(event.global_index, event.sender,
        event.index, event.signature.try(&.dup), event.message, event.timestamp,
        event.salt, event.previous_messages.map(&.dup),
        event.unsigned_content.try { |text| copy_text(text) }, event.filter_type,
        event.filter_mask.try(&.dup), event.chat_type, copy_text(event.network_name),
        event.network_target_name.try { |text| copy_text(text) })
    end

    private def copy_event(event : Rosegold::Event::PlayerJoined)
      Rosegold::Event::PlayerJoined.new(copy_entry(event.entry))
    end

    private def copy_event(event : Rosegold::Event::PlayerLeft)
      Rosegold::Event::PlayerLeft.new(copy_entry(event.entry))
    end

    private def forward_events
      {% for type in [Rosegold::Event::Tick, Rosegold::Event::HealthChanged,
                      Rosegold::Event::ExperienceChanged, Rosegold::Event::Died,
                      Rosegold::Event::PlayerJoined, Rosegold::Event::PlayerLeft,
                      Rosegold::Clientbound::SystemChatMessage,
                      Rosegold::Clientbound::PlayerChatMessage,
                      Rosegold::Clientbound::DisguisedChatMessage,
                      Rosegold::Clientbound::SetContainerContent,
                      Rosegold::Clientbound::SetSlot,
                      Rosegold::Clientbound::BossEvent] %}
        @bot.client.on({{type}}) { |event| @events.emit_event(copy_event(event)) }
      {% end %}
      @bot.client.on(Rosegold::Event::ContainerOpened) do |event|
        @events.emit_event(ContainerOpened.new(event.window_type, event.title, Menu.new(event.menu)))
      end
    end

    {% for type in [Rosegold::Event::Tick, Rosegold::Event::HealthChanged,
                    Rosegold::Event::ExperienceChanged, Rosegold::Event::Died,
                    Rosegold::Event::PlayerJoined, Rosegold::Event::PlayerLeft,
                    Rosegold::Clientbound::SystemChatMessage,
                    Rosegold::Clientbound::PlayerChatMessage,
                    Rosegold::Clientbound::DisguisedChatMessage,
                    Rosegold::Clientbound::SetContainerContent,
                    Rosegold::Clientbound::SetSlot,
                    Rosegold::Clientbound::BossEvent, ContainerOpened] %}
      # Subscribes to an allowed observation. Spawn work that waits for ticks.
      def on(event_type : {{type}}.class, id : UUID = UUID.random, &block : {{type}} ->)
        @events.on(event_type, id: id, &block)
      end

      # Removes an allowed observation subscription.
      def off(event_type : {{type}}.class, id : UUID)
        @events.off(event_type, id)
        nil
      end

      # Receives the next allowed observation once.
      def once(event_type : {{type}}.class, &block : {{type}} ->)
        @events.once(event_type, &block)
      end

      # Waits for an allowed observation, returning nil on timeout.
      def wait_for(event_type : {{type}}.class, timeout : Time::Span = 5.seconds)
        @events.wait_for(event_type, timeout)
      end

      # Runs an action and waits for an allowed observation, raising on timeout.
      def wait_for(event_type : {{type}}.class, timeout : Time::Span = 5.seconds, &)
        @events.wait_for(event_type, timeout) { yield }
      end
    {% end %}

    # Connects and returns the restricted bot after spawning.
    def self.join_game(address : String = DEFAULT_ADDRESS, timeout_ticks : Int32 = 1200)
      new(address).join_game(timeout_ticks)
    end

    # Connects with the *offline* username described on `#initialize`, or
    # authenticates when it is nil, and returns the restricted bot after spawning.
    def self.join_game(address : String = DEFAULT_ADDRESS, timeout_ticks : Int32 = 1200, *, offline : String?)
      new(address, offline).join_game(timeout_ticks)
    end

    # Connects and returns the restricted bot after spawning.
    def join_game(timeout_ticks : Int32 = 1200) : self
      @bot.join_game(timeout_ticks)
      self
    end

    # Connects, yields this bot, and disconnects even if the script raises.
    def join_game(timeout_ticks : Int32 = 1200, &)
      join_game(timeout_ticks)
      yield self
    ensure
      disconnect("Script finished") if connected?
    end

    # Returns host; see the bot legality checklist for its status.
    def host
      @bot.host
    end

    # Returns port; see the bot legality checklist for its status.
    def port
      @bot.port
    end

    # Returns connected; see the bot legality checklist for its status.
    def connected?
      !!@bot.connected?
    end

    # Returns spawned; see the bot legality checklist for its status.
    def spawned?
      @bot.spawned?
    end

    # Returns uuid; see the bot legality checklist for its status.
    def uuid
      @bot.uuid
    end

    # Returns username; see the bot legality checklist for its status.
    def username
      @bot.username
    end

    # Returns the permitted health observation.
    def health
      @bot.health
    end

    # Returns the permitted food observation.
    def food
      @bot.food
    end

    # Returns saturation; see the bot legality checklist for its status.
    def saturation
      @bot.saturation
    end

    # Returns sneaking; see the bot legality checklist for its status.
    def sneaking?
      @bot.sneaking?
    end

    # Returns sprinting; see the bot legality checklist for its status.
    def sprinting?
      @bot.sprinting?
    end

    # Returns the permitted speed level observation.
    def speed_level
      @bot.speed_level
    end

    # Returns the permitted slowness level observation.
    def slowness_level
      @bot.slowness_level
    end

    # Returns the permitted jump boost level observation.
    def jump_boost_level
      @bot.jump_boost_level
    end

    # Returns the permitted has slow falling observation.
    def has_slow_falling?
      @bot.has_slow_falling?
    end

    # Returns the permitted levitation level observation.
    def levitation_level
      @bot.levitation_level
    end

    # Returns the permitted x observation.
    def x
      @bot.x
    end

    # Returns the permitted y observation.
    def y
      @bot.y
    end

    # Returns the permitted z observation.
    def z
      @bot.z
    end

    # Returns the permitted location observation.
    def location
      @bot.location
    end

    # Returns the permitted feet observation.
    def feet
      @bot.feet
    end

    # Returns the permitted riding observation.
    def riding
      @bot.riding
    end

    # Returns the permitted riding observation.
    def riding?(type : String? = nil)
      @bot.riding?(type)
    end

    # Returns the permitted disconnect reason observation.
    def disconnect_reason
      @bot.disconnect_reason
    end

    # Returns the permitted dead observation.
    def dead?
      @bot.dead?
    end

    # Returns look; see the bot legality checklist for its status.
    def look
      @bot.look
    end

    # Returns yaw; see the bot legality checklist for its status.
    def yaw
      @bot.yaw
    end

    # Returns pitch; see the bot legality checklist for its status.
    def pitch
      @bot.pitch
    end

    # Returns the permitted hotbar selection observation.
    def hotbar_selection
      @bot.hotbar_selection
    end

    # Returns should eat; see the bot legality checklist for its status.
    def should_eat?
      @bot.should_eat?
    end

    # Returns the permitted full health observation.
    def full_health?
      @bot.full_health?
    end

    # Returns the permitted experience level observation.
    def experience_level
      @bot.experience_level.to_i32
    end

    # Returns experience progress; see the bot legality checklist for its status.
    def experience_progress
      @bot.experience_progress
    end

    # Returns total experience; see the bot legality checklist for its status.
    def total_experience
      @bot.total_experience
    end

    # Returns the permitted auto respawn observation.
    def auto_respawn?
      @bot.auto_respawn?
    end

    # Performs connect through the core DSL without returning internals.
    def connect : Nil
      @bot.connect
      nil
    end

    # Performs disconnect through the core DSL without returning internals.
    def disconnect(reason : String) : Nil
      @bot.disconnect(reason)
      nil
    end

    # Performs respawn through the core DSL without returning internals.
    def respawn(timeout_ticks : Int32 = 1200) : Nil
      @bot.respawn(timeout_ticks)
      nil
    end

    # Performs chat through the core DSL without returning internals.
    def chat(message : String) : Nil
      @bot.chat(message)
      nil
    end

    # Waits for the next tick. Always returns nil here. A wait that times out
    # looks the same as a tick, so a loop that waits on a condition needs its own
    # bound and a `connected?` check.
    def wait_tick : Nil
      @bot.wait_tick
      nil
    end

    # Waits for *ticks* ticks. Always returns nil here, and a timed-out wait looks
    # the same as a tick; check `connected?` in loops.
    def wait_ticks(ticks : Int32) : Nil
      @bot.wait_ticks(ticks)
      nil
    end

    # Performs sneak through the core DSL without returning internals.
    def sneak(sneaking : Bool = true) : Nil
      @bot.sneak(sneaking)
      nil
    end

    # Performs sprint through the core DSL without returning internals.
    def sprint(sprinting : Bool = true) : Nil
      @bot.sprint(sprinting)
      nil
    end

    # Performs stop using hand through the core DSL without returning internals.
    def stop_using_hand : Nil
      @bot.stop_using_hand
      nil
    end

    # Performs stop digging through the core DSL without returning internals.
    def stop_digging : Nil
      @bot.stop_digging
      nil
    end

    # Sets look through the vanilla controls.
    def look=(value : Rosegold::Look | Rosegold::Vec3d)
      @bot.look=(value)
    end

    # Sets yaw through the vanilla controls.
    def yaw=(value : Float64)
      @bot.yaw=(value)
    end

    # Sets pitch through the vanilla controls.
    def pitch=(value : Float64)
      @bot.pitch=(value)
    end

    # Performs look at through the core DSL without returning internals.
    def look_at(location : Rosegold::Vec3d) : Nil
      @bot.look_at(location)
      nil
    end

    # Performs look at horizontal through the core DSL without returning internals.
    def look_at_horizontal(location : Rosegold::Vec3d) : Nil
      @bot.look_at_horizontal(location)
      nil
    end

    # Walks straight toward *location* and waits for arrival. Steering and arrival
    # use only x and z: a `Vec3d` gives the exact x and z and its y is ignored, and
    # a `Vec3i` means the column center (x + 0.5, z + 0.5). The bot does not climb
    # or descend to a height; steps and gravity act on their own, and jumps are up
    # to the script. Raises `Rosegold::Physics::MovementStuck` after
    # *stuck_timeout_ticks* consecutive stuck ticks; 0 or less disables the check.
    # Returns without raising, possibly without arriving, when physics is paused at
    # the call, a manual control grant is active or arrives, another move replaces
    # the goal, or the connection ends. A pause during the move does not end it.
    def move_to(location : Rosegold::Vec3d | Rosegold::Vec3i, stuck_timeout_ticks : Int32 = 60) : Nil
      @bot.move_to(location, stuck_timeout_ticks)
      nil
    end

    # Performs stop moving through the core DSL without returning internals.
    def stop_moving : Nil
      @bot.stop_moving
      nil
    end

    # Performs start jump through the core DSL without returning internals.
    def start_jump : Nil
      @bot.start_jump
      nil
    end

    # Performs stop jump through the core DSL without returning internals.
    def stop_jump : Nil
      @bot.stop_jump
      nil
    end

    # Performs jump by height through the core DSL without returning internals.
    def jump_by_height(height : Number = 1, timeout_ticks : Int32 = 20) : Nil
      @bot.jump_by_height(height, timeout_ticks)
      nil
    end

    # Performs land on ground through the core DSL without returning internals.
    def land_on_ground(timeout_ticks : Int32 = 120) : Nil
      @bot.land_on_ground(timeout_ticks)
      nil
    end

    # Performs unsneak through the core DSL without returning internals.
    def unsneak : Nil
      @bot.unsneak
      nil
    end

    # Performs unsprint through the core DSL without returning internals.
    def unsprint : Nil
      @bot.unsprint
      nil
    end

    # Performs leave bed through the core DSL without returning internals.
    def leave_bed : Nil
      @bot.leave_bed
      nil
    end

    # Selects the main-hand hotbar slot, numbered 1 through 9. Mining, placing, and
    # main-hand item use act on this slot's item, so select it first, e.g.
    # `bot.inventory.pick!("iron_axe")`. Raises `ArgumentError` for other values
    # from 0 to 255 and `OverflowError` for integers outside that range. The write
    # is ignored with a warning while a manual controller holds control.
    def hotbar_selection=(value : Int)
      @bot.hotbar_selection=(value.to_u8)
    end

    # Performs swap hands through the core DSL without returning internals.
    def swap_hands(timeout : Time::Span = 5.seconds) : Nil
      @bot.swap_hands(timeout)
      nil
    end

    # Performs drop hand single through the core DSL without returning internals.
    def drop_hand_single : Nil
      @bot.drop_hand_single
      nil
    end

    # Performs drop hand full through the core DSL without returning internals.
    def drop_hand_full : Nil
      @bot.drop_hand_full
      nil
    end

    # Middle-clicks the block the crosshair actually hits, with reach and
    # occlusion as in vanilla. Sends nothing on air, an entity, or a hit out of
    # reach. A script sees the result only through the bot's own inventory and
    # selected slot (core's TRACE packet log, an operator diagnostic, also records
    # the position). There is no raw-coordinate pick: the facade never picks
    # a block the crosshair is not on.
    def pick_block(include_data : Bool = false) : Nil
      @bot.pick_block(include_data)
      nil
    end

    # Turns to *look*, then picks the block the crosshair hits. Sends nothing if
    # the turn is refused or interrupted.
    def pick_block(look : Rosegold::Look, include_data : Bool = false) : Nil
      @bot.pick_block(look, include_data)
      nil
    end

    # Turns to *yaw* and *pitch* in degrees, then picks the block the crosshair
    # hits. Sends nothing if the turn is refused or interrupted.
    def pick_block(yaw : Number, pitch : Number, include_data : Bool = false) : Nil
      @bot.pick_block(yaw, pitch, include_data)
      nil
    end

    # Aims at the center of *expected*, then picks whatever block the crosshair
    # actually hits, which can be a different block (for example one behind a
    # thin block). *expected* is an aim hint, not a coordinate to pick.
    def pick_block(expected : Rosegold::Vec3i, include_data : Bool = false) : Nil
      @bot.pick_block(expected, include_data)
      nil
    end

    # Holds use with *hand* until `#stop_using_hand`. *hand* defaults to
    # `:main_hand`; pass `:off_hand` explicitly. There is no automatic off-hand
    # fallback here.
    def start_using_hand(hand : Rosegold::Hand = :main_hand) : Nil
      @bot.start_using_hand(hand)
      nil
    end

    # Queues one use tap with *hand*, optionally aiming at *target* first. *hand*
    # defaults to `:main_hand`; pass `:off_hand` explicitly. There is no automatic
    # off-hand fallback here. The tap is dropped during an active use or a staged
    # break: call `#stop_digging` or `#stop_using_hand`, wait one tick, then tap.
    def use_hand(target : Rosegold::Vec3d | Rosegold::Look | Nil = nil, hand : Rosegold::Hand = :main_hand) : Nil
      @bot.use_hand(target, hand)
      nil
    end

    # Aims at *face* of *block* (default `:top`) and queues one main-hand use. The
    # item to place must already be in the selected hotbar slot. *face* is the
    # top-level `BlockFace`: `BlockFace::Top` or `:top`, not `Rosegold::BlockFace`.
    # It does not wait for the server and returns no result, so confirm through
    # your own observed state; `#place_until_used` watches the held count. Like
    # `#use_hand`, the tap is dropped during a staged break: `#stop_digging`, wait
    # one tick, then place.
    def place_block_against(block : Rosegold::Vec3i, face : ::BlockFace = ::BlockFace::Top) : Nil
      @bot.place_block_against(block, face)
      nil
    end

    # Performs eat through the core DSL without returning internals.
    def eat : Nil
      @bot.eat
      nil
    end

    # Performs eat! through the core DSL without returning internals.
    def eat! : Nil
      @bot.eat!
      nil
    end

    # Performs craft through the core DSL without returning internals.
    def craft(item_name : String, count : Int32 = 1, table : Rosegold::Vec3i? = nil) : Nil
      @bot.craft(item_name, count, table)
      nil
    end

    # Performs craft all through the core DSL without returning internals.
    def craft_all(item_name : String, table : Rosegold::Vec3i? = nil) : Nil
      @bot.craft_all(item_name, table)
      nil
    end

    # Performs craft pattern through the core DSL without returning internals.
    def craft_pattern(pattern : Array(Array(String?)), count : Int32 = 1, table : Rosegold::Vec3i? = nil) : Nil
      @bot.craft_pattern(pattern, count, table)
      nil
    end

    # Aims at the center of *face* of *block*, then holds attack until
    # `#stop_digging`. Without *face* it picks one as `#dig(ticks, block, face)`
    # does. The aim point is geometry only.
    def start_digging(block : Rosegold::Vec3i, face : ::BlockFace? = nil) : Nil
      @bot.start_digging(self.class.dig_point(block, face, @bot.eyes))
      nil
    end

    # Optionally aims at *target*, then holds attack until `#stop_digging`. The
    # main-hand item sets break time. The hold does not end when a block breaks;
    # see `#dig`.
    def start_digging(target : Rosegold::Vec3d | Rosegold::Look | Nil = nil) : Nil
      @bot.start_digging(target)
      nil
    end

    # Aims at the center of *face* of *block*, then holds attack for *ticks* tick
    # waits as `#dig(ticks, target)` does. *face* is the top-level `BlockFace`
    # (`BlockFace::Bottom` or `:bottom`, not `Rosegold::BlockFace`); `:bottom`
    # cuts a log overhead from inside a trunk cell. Without *face*: Top or Bottom when the
    # eye is over or under the block's footprint, otherwise the side facing the eye
    # on the axis with the larger offset (x wins a tie). The point comes only from
    # *block*, *face*, and the bot's own eye position, so it does not check that
    # the block exists, is reachable, or that the face is uncovered. A block
    # between the eye and the face can be hit instead.
    def dig(ticks : Int32, block : Rosegold::Vec3i, face : ::BlockFace? = nil) : Nil
      @bot.dig(ticks, self.class.dig_point(block, face, @bot.eyes))
      nil
    end

    # Optionally aims at *target*, holds attack for *ticks* tick waits (a wait can
    # time out), then releases. There is no `ensure`: if a wait raises, this
    # release is skipped and attack may stay held. It does not release when a
    # block breaks. After a staged survival FINISH the hold waits 5 eligible
    # ticks; creative breaks wait too. After an instant survival break it can
    # start the next block on the next eligible tick, or retry the same block if
    # the server refuses the break. In survival or adventure, a held press on air
    # or nothing is a miss with a ten-tick wait. A fresh press is dropped during an
    # active item use, with a piercing weapon in the main hand, or during a miss
    # wait; those states pause a held attack. Adventure mode digs only with
    # `can_break`. The main-hand item sets break time (vanilla rules); size
    # *ticks* with `#estimated_break_ticks`.
    def dig(ticks : Int32, target : Rosegold::Vec3d | Rosegold::Look | Nil = nil) : Nil
      @bot.dig(ticks, target)
      nil
    end

    # Estimates ticks to break the named block from the bot's own state and what
    # the caller declares. It reads the held main-hand item (tool tier,
    # Efficiency), the bot's own Haste, Conduit Power and Mining Fatigue effects,
    # Aqua Affinity on its own helmet, and the server's block tags from
    # configuration (static data). It makes no direct world or block lookup;
    # *block_name* is the caller's own knowledge.
    #
    # Facts that would need a world read or a gamemode check are yours to
    # declare. *on_ground* (default `true`) says the bot stands on a block;
    # airborne digging is five times slower. *submerged* (default `false`) says
    # its eyes are in water; without Aqua Affinity that is slower. *creative*
    # (default `false`, survival) computes creative break time, so the result
    # never reveals the gamemode.
    #
    # Server attribute modifiers (mining efficiency, block break speed,
    # submerged mining speed) are not included, so the estimate can differ from
    # what the server applies.
    #
    # A result of 0 means there is no timed hold to size: *creative* is set, the
    # block is unbreakable (negative hardness, such as bedrock), or the speed is
    # zero. Treat 0 as "don't dig"; *buffer_ticks* is not added to it. An
    # instant break returns 1.
    #
    # Otherwise *buffer_ticks* is added. It defaults to 0 and must be zero or
    # positive. A held dig's Float32 progress sum can need more ticks than the
    # estimate, more for slow breaks. The destroy delay after a previous break
    # (5 eligible ticks) is separate and not included. It speeds nothing up; it
    # only sizes a hold.
    #
    # Raises `ArgumentError` if *buffer_ticks* is negative or *block_name* is not
    # a block of the active version.
    #
    # ```
    # ticks = bot.estimated_break_ticks("oak_log")
    # bot.dig(ticks + 1, log, BlockFace::East) if ticks > 0
    # ```
    def estimated_break_ticks(block_name : String, *, buffer_ticks : Int32 = 0, on_ground : Bool = true,
                              submerged : Bool = false, creative : Bool = false) : Int32
      raise ArgumentError.new("buffer_ticks must be zero or positive") if buffer_ticks < 0

      block = Rosegold::MCData.default.blocks.find { |entry| entry.id_str == block_name } ||
              raise ArgumentError.new("Unknown block name: #{block_name}")
      client = @bot.client
      tags = client.tags.try(&.tag_types.find { |tag_type| tag_type[:type] == "minecraft:block" }).try(&.[:tags])
      aqua_affinity = !!client.inventory_menu.helmet.enchantments["aqua_affinity"]?
      # A fresh Player keeps server attributes and the physics ground flag out.
      own_state = Rosegold::Player.new
      own_state.effects = client.player.effects.dup
      own_state.on_ground = on_ground
      ticks = block.break_time(@bot.main_hand, own_state, creative,
        submerged: submerged, aqua_affinity: aqua_affinity, block_tags: tags)
      ticks.zero? ? 0 : ticks + buffer_ticks
    end

    # Holds attack on *block*, releasing on a wear cue, when the core moves off
    # the block, at the cap, or when the tool changes. Returns a `DigCue`.
    #
    # The hold releases within a tick of the core moving off *block*: after it
    # sends the finishing dig, after an instant break, or when the crosshair
    # moves to another block. If the core does not stage *block* on the first
    # tick (an instant break, a miss, an entity or other block in the way, or an
    # active item use), it releases then. The core can still send a START on a
    # newly exposed or newly aimed block in that tick (fluid left by an instant
    # break, a cell that turned to air, crosshair drift), so aim where that is
    # harmless. If *block_name* is given without *cap_ticks* and its estimate is
    # 1 (an instant break), the call is a tap: it presses, waits one tick and
    # releases, whatever the core stages. Passing *cap_ticks* overrides the tap
    # and uses the normal release. A release with no cue yet polls up to
    # *late_ticks* more ticks, without digging, for a late wear increase.
    #
    # The cap is a backstop. It is *cap_ticks* if given, which must be
    # positive. Otherwise, for a non-instant estimate, it is
    # `estimated_break_ticks(block_name)` plus 5 (a destroy delay carried over
    # from a previous break) plus 3 of margin. Declare
    # *on_ground* (default `true`) and *submerged* (eyes in water, default
    # `false`) as for `#estimated_break_ticks`; this helper does not read them,
    # so the caller declares them and they are forwarded to it. Pass
    # *cap_ticks* when the estimate misses something else, such as server
    # attribute modifiers, and leave *block_name* out if they make breaks faster
    # than the estimate. With neither *cap_ticks* nor *block_name* this raises
    # `ArgumentError`.
    # If *block_name* is given and its estimate is 0, this returns
    # `NotDiggable` without digging, even with *cap_ticks*. The main hand must
    # hold an item with durability, or this returns `NoTool`; a tool without
    # mining wear (a shield, a bow) cannot return `Worn` from breaking the
    # block. If the selected slot, its item id or its components other than
    # damage change, it returns `ToolChanged`; a replacement identical except
    # for damage cannot be told apart in inventory and reads as the same tool. A change during
    # the aim returns `ToolChanged`, but the press is already queued under the
    # same authority as the aim, so one press still goes out with the changed
    # tool. If the connection drops, `Disconnected`.
    #
    # Wear is a cue, not proof the block broke. It can come from hitting an
    # entity, or from a delayed slot update for an earlier action landing in
    # the window, and it does not say which block. If *block_name* is given and
    # the core still stages *block*, wear before the estimated break tick is
    # treated as late wear from an earlier action and does not end the hold.
    # No wear proves nothing: the block may still stand, Unbreaking may
    # have skipped the damage, the update may be late, and zero-hardness blocks
    # never wear the tool, so they cannot return `Worn` from breaking the block,
    # though unrelated late wear, a tool change or a disconnect can still give
    # another cue. `Unconfirmed` is not a failure. Callers should not repeat a hold on wear alone, and should
    # confirm by a later observation (an arrival into a cell that should now be
    # clear, an item count).
    def dig_until_wear(block : Rosegold::Vec3i, face : ::BlockFace? = nil, *, block_name : String? = nil,
                       cap_ticks : Int32? = nil, late_ticks : Int32 = 10, on_ground : Bool = true,
                       submerged : Bool = false) : DigCue
      raise ArgumentError.new("late_ticks must be zero or positive") if late_ticks < 0
      raise ArgumentError.new("cap_ticks must be positive") if cap_ticks && cap_ticks <= 0
      raise ArgumentError.new("dig_until_wear needs cap_ticks or block_name") unless cap_ticks || block_name
      if block_name
        estimate = estimated_break_ticks(block_name, on_ground: on_ground, submerged: submerged)
        return DigCue::NotDiggable if estimate == 0
      end
      cap = self.class.hold_ticks(estimate, cap_ticks)

      tool = main_hand
      return DigCue::NoTool if tool.empty? || tool.max_durability == 0
      slot = hotbar_selection
      identity = self.class.tool_identity(tool)
      before = tool.damage
      changed = -> { hotbar_selection != slot || self.class.tool_identity(main_hand) != identity }
      check = -> : DigCue? do
        return DigCue::Disconnected unless connected?
        return DigCue::ToolChanged if changed.call
        main_hand.damage > before ? DigCue::Worn : nil
      end

      begin
        start_digging(block, face)
        return DigCue::ToolChanged if changed.call
        cap.times do |tick|
          wait_tick
          cue = check.call
          staged = @bot.block_break_target == block
          if cue == DigCue::Worn && self.class.stale_wear?(staged, tick + 1, estimate)
            before = main_hand.damage
          elsif cue
            return cue
          end
          break unless staged
        end
      ensure
        stop_digging
      end

      late_ticks.times do
        wait_tick
        cue = check.call
        return cue if cue
      end
      DigCue::Unconfirmed
    end

    # Queues one main-hand tap as `#place_block_against` does, then watches the
    # held stack for up to *window_ticks* tick waits. It never retries.
    # `NothingHeld` returns without acting. A selected slot or held item change
    # during the aim returns `ItemChanged`; if the aim kept input authority,
    # the one tap is already queued to go out with the changed item.
    #
    # The first count is read just after the aim. The helper returns `Used`
    # when the count drops between consecutive samples (including to zero),
    # `ItemChanged` on another slot or item, or `Disconnected` on disconnect.
    # `Used` can come from an earlier action's late update, so it does not
    # prove this tap placed anything or identify a cell.
    #
    # `Unconfirmed` means the window ended without a cue. Creative mode keeps
    # the count, a pickup and use in the same sample can hide a drop, and an
    # update can arrive late. Retry only from a fresh aim. If the server freezes
    # ticking, the aim can wait indefinitely, and the window counts `#wait_tick`
    # timeouts, so a queued tap can still go out after `Unconfirmed`.
    def place_until_used(block : Rosegold::Vec3i, face : ::BlockFace = ::BlockFace::Top, *,
                         window_ticks : Int32 = 20) : PlaceCue
      raise ArgumentError.new("window_ticks must be positive") if window_ticks <= 0
      held = main_hand
      return PlaceCue::NothingHeld if held.empty?
      slot = hotbar_selection
      identity = self.class.tool_identity(held)

      place_block_against(block, face)
      return PlaceCue::Disconnected unless connected?
      held = main_hand
      return PlaceCue::ItemChanged if hotbar_selection != slot || held.empty? || self.class.tool_identity(held) != identity
      previous_count = held.count

      window_ticks.times do
        wait_tick
        return PlaceCue::Disconnected unless connected?
        held = main_hand
        cue = self.class.place_cue(hotbar_selection != slot, held, identity, previous_count)
        return cue if cue
        previous_count = held.count
      end
      PlaceCue::Unconfirmed
    end

    # Performs attack through the core DSL without returning internals.
    def attack(target : Rosegold::Vec3d | Rosegold::Look | Nil = nil) : Nil
      @bot.attack(target)
      nil
    end

    # Sets auto respawn through the vanilla controls.
    def auto_respawn=(value : Bool)
      @bot.auto_respawn=(value)
    end

    # Walks to the exact *x* and *z*. Raises and returns like `#move_to(location)`.
    def move_to(x : Float, z : Float, stuck_timeout_ticks : Int32 = 60) : Nil
      @bot.move_to(x, z, stuck_timeout_ticks)
      nil
    end

    # Walks to the column center (x + 0.5, z + 0.5). Raises and returns like
    # `#move_to(location)`.
    def move_to(x : Int, z : Int, stuck_timeout_ticks : Int32 = 60) : Nil
      @bot.move_to(x, z, stuck_timeout_ticks)
      nil
    end

    # Walks to the center of column (*x*, *z*) and returns whether the bot's own
    # feet ended within *tolerance* (horizontal distance, as `#move_to` measures
    # it) of (x + 0.5, z + 0.5) and no more than 0.5 below where they started.
    # True means within tolerance when it returns; momentum may still slide the
    # bot a little. `#move_to` stops within 0.1, so a smaller *tolerance* can
    # return false without moving. `#move_to` can return without arriving, and
    # `Rosegold::Physics::MovementStuck` counts as false. It walks straight, so
    # route through known-clear cells one axis at a time and handle false
    # (stop, back off or skip) instead of continuing.
    def move_to_cell(x : Int, z : Int, stuck_timeout_ticks : Int32 = 60, tolerance : Float64 = 0.1) : Bool
      start = @bot.feet
      begin
        move_to(x, z, stuck_timeout_ticks)
      rescue Rosegold::Physics::MovementStuck
        return false
      end
      self.class.cell_arrival?(start, @bot.feet, x, z, tolerance)
    end

    protected def self.cell_arrival?(start : Rosegold::Vec3d, feet : Rosegold::Vec3d, x : Int, z : Int,
                                     tolerance : Float64) : Bool
      offset = Rosegold::Vec3d.new(feet.x - (x + 0.5), 0.0, feet.z - (z + 0.5))
      offset.length <= tolerance && start.y - feet.y <= 0.5
    end

    protected def self.hold_ticks(estimate : Int32?, cap_ticks : Int32?) : Int32
      return cap_ticks if cap_ticks
      estimate.not_nil! <= 1 ? 1 : estimate.not_nil! + 5 + 3
    end

    protected def self.stale_wear?(staged : Bool, held : Int32, estimate : Int32?) : Bool
      staged && !estimate.nil? && held < estimate
    end

    protected def self.place_cue(selection_changed : Bool, held : Rosegold::Slot, identity, previous_count : UInt32) : PlaceCue?
      return PlaceCue::ItemChanged if selection_changed
      return PlaceCue::Used if held.empty?
      return PlaceCue::ItemChanged if tool_identity(held) != identity
      held.count < previous_count ? PlaceCue::Used : nil
    end

    protected def self.tool_identity(slot : Rosegold::Slot)
      components = slot.components_to_add.compact_map do |name, component|
        next if name == "damage"
        if component.is_a?(Rosegold::DataComponents::Enchantments)
          {name, component.enchantments.to_a.sort!.to_s}
        else
          buffer = Minecraft::IO::Memory.new
          component.write(buffer)
          {name, buffer.to_slice.hexstring}
        end
      end
      {slot.item_id_int, components.sort!, slot.components_to_remove.to_a.sort!}
    end

    # Computes a destination using only the bot's own position.
    def move_to(stuck_timeout_ticks : Int32 = 10, &block : Rosegold::Vec3d -> Rosegold::Vec3d) : Nil
      @bot.move_to(stuck_timeout_ticks, &block)
      nil
    end

    # Computes a new orientation from the current orientation.
    def look(&block : Rosegold::Look -> Rosegold::Look) : Nil
      @bot.look(&block)
      nil
    end

    # Face of *block* chosen for *eye* from geometry alone; see `#dig(ticks, block, face)`.
    protected def self.auto_face(block : Rosegold::Vec3i, eye : Rosegold::Vec3d) : ::BlockFace
      offset = eye - block.centered_3d
      if offset.x.abs < 0.5 && offset.z.abs < 0.5
        offset.y >= 0 ? ::BlockFace::Top : ::BlockFace::Bottom
      elsif offset.x.abs >= offset.z.abs
        offset.x > 0 ? ::BlockFace::East : ::BlockFace::West
      else
        offset.z > 0 ? ::BlockFace::South : ::BlockFace::North
      end
    end

    # Center of the chosen face, or the block center when the eye sits on that
    # point and a look toward it would have no direction.
    protected def self.dig_point(block : Rosegold::Vec3i, face : ::BlockFace?, eye : Rosegold::Vec3d) : Rosegold::Vec3d
      point = (face || auto_face(block, eye)) + block
      (eye - point).len_sq < 1e-12 ? block.centered_3d : point
    end

    # The bot's own eye position.
    def eyes
      @bot.eyes
    end

    # Returns the selected inventory item as a detached snapshot.
    def main_hand
      inventory.main_hand
    end

    # Returns the bot's potion effects, detached from live state.
    def effects
      @bot.effects.map(&.dup)
    end

    # Looks up a potion effect by name.
    def effect_by_name(name)
      @bot.effect_by_name(name).try(&.dup)
    end

    # Returns only server-provided tab-list entries.
    def tab_list
      @bot.client.player_list.values.map { |entry| copy_entry(entry) }
    end

    # Returns the server-provided boss bars.
    def boss_bar_states
      @bot.client.boss_bar_states.map do |state|
        Rosegold::BossBarState.new(state.uuid, copy_text(state.title), state.health,
          state.color, state.division, state.flags)
      end
    end

    # Enchants carried inventory at a caller-selected, already aimed-at table.
    def enchant(spec : String | UInt32, *, option : Int32, timeout : Time::Span = 5.seconds)
      @bot.enchant(spec, option: option, timeout: timeout)
    end

    # Selects an inventory item through a detached predicate argument.
    def enchant(spec : Rosegold::Slot -> _, *, option : Int32, timeout : Time::Span = 5.seconds)
      enchant(option: option, timeout: timeout) { |slot| spec.call(slot) }
    end

    # Selects the inventory item to enchant with an inventory-only predicate.
    def enchant(*, option : Int32, timeout : Time::Span = 5.seconds, &spec : Rosegold::Slot -> _)
      @bot.enchant(option: option, timeout: timeout) { |slot| spec.call(InventorySnapshot.copy(slot)) }
    end

    # Opens the aimed-at container and closes it after the block exits.
    def open_container(timeout : Time::Span = 5.seconds, &) : Nil
      @bot.open_container(timeout) { yield }
      nil
    end

    # Opens a container and yields only its restricted handle.
    def open_container_handle(timeout : Time::Span = 5.seconds, &) : Nil
      @bot.open_container_handle(timeout) { |handle| yield ContainerHandle.new(handle) }
      nil
    end

    # Opens a command-driven container and yields its restricted handle.
    def open_container_handle(command : String, timeout : Time::Span = 5.seconds, &) : Nil
      @bot.open_container_handle(command, timeout) { |handle| yield ContainerHandle.new(handle) }
      nil
    end

    # Runs a command and checks only server chat for confirmation.
    def run_command_with_confirmation(command : String, expected_message : String, max_tries : Int32 = 3, inverse_message : String? = nil)
      @bot.run_command_with_confirmation(command, expected_message, max_tries, inverse_message)
    end

    # Starts a loopback-only viewer for a human Minecraft client.
    def start_spectating(port : Int32 = 25566) : Nil
      raise "Spectator already started" if @spectator
      server = Rosegold::SpectateServer.new("127.0.0.1", port)
      server.attach_client(@bot.client)
      server.start
      @spectator = server
      nil
    end

    # Stops the human viewer without exposing its relay or client.
    def stop_spectating : Nil
      @spectator.try(&.stop)
      @spectator = nil
      nil
    end
  end
end

module Rosegold::CivMC
  # Directional input state without a reference to the physics controller.
  class MovementKeys
    def initialize(@keys : Rosegold::MovementKeys); end

    delegate state, forward?, backward?, left?, right?, none?, to: @keys

    # Tests the supplied directional input flags.
    def pressed?(keys : Rosegold::MovementKeys::Key) : Bool
      @keys.pressed?(keys)
    end

    # Sets the directional input flags.
    def state=(value : Rosegold::MovementKeys::Key)
      @keys.state = value
    end

    # Presses the supplied movement inputs.
    def press(*keys : Rosegold::MovementKeys::Key) : Nil
      @keys.press(*keys)
      nil
    end

    # Releases the supplied movement inputs.
    def release(*keys : Rosegold::MovementKeys::Key) : Nil
      @keys.release(*keys)
      nil
    end

    # Releases all directional inputs.
    def release_all : Nil
      @keys.release_all
      nil
    end
  end
end
