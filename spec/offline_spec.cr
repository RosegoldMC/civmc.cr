require "spec"
require "../src/rosegold-civmc"

class Rosegold::CivMC::Bot
  def test_offline
    @bot.client.offline
  end
end

describe "offline identity" do
  # Reference: Java UUID.nameUUIDFromBytes("OfflinePlayer:Notch".getBytes(UTF_8)), the id an
  # online-mode=false server assigns to Notch; also Python hashlib.md5 with version 3 and RFC 4122 bits.
  it "derives the Java offline UUID" do
    Rosegold::CivMC::Bot.offline_uuid("Notch").to_s.should eq("b50ad385-829d-3141-a216-7e7d7539ba7f")
    Rosegold::CivMC::Bot.offline_uuid("Player_1").to_s.should eq("914e9094-dd43-376a-a052-b63bf94389aa")
  end

  it "builds the client with the offline identity and the parsed address" do
    bot = Rosegold::CivMC::Bot.new("localhost:25570", offline: "Notch")
    bot.test_offline.should eq({uuid: "b50ad385-829d-3141-a216-7e7d7539ba7f", username: "Notch"})
    bot.host.should eq("localhost")
    bot.port.should eq(25570)
  end

  it "stays authenticated by default" do
    Rosegold::CivMC::Bot.new("localhost:25565").test_offline.should be_nil
  end

  it "rejects invalid usernames" do
    ["", "a" * 17, "bad name", "ünï", "a-b", "a\n"].each do |name|
      expect_raises(ArgumentError) { Rosegold::CivMC::Bot.new("localhost:25565", offline: name) }
    end
    Rosegold::CivMC::Bot.new("localhost:25565", offline: "a" * 16)
  end
end
