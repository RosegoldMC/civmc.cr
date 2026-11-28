require "spec"
require "http/client"
require "../src/rosegold-civmc"
require "../src/rosegold-civmc/viewer"

class Rosegold::CivMC::Bot
  def test_client
    @bot.client
  end
end

private def with_viewer_secret(value : String?, &)
  previous = ENV["ROSEGOLD_VIEWER_SECRET"]?
  ENV["ROSEGOLD_VIEWER_SECRET"] = value
  yield
ensure
  ENV["ROSEGOLD_VIEWER_SECRET"] = previous
end

private def pair_status(url : String, secret : String) : HTTP::Status
  origin = url.rchop("/")
  headers = HTTP::Headers{"Origin" => origin, "Authorization" => "Bearer #{secret}"}
  HTTP::Client.post("#{origin}/session", headers: headers).status
end

describe "Rosegold::CivMC::Bot viewer" do
  it "returns only the URL" do
    typeof(Rosegold::CivMC::Bot.new.start_viewer).should eq(String?)
  end

  it "serves on loopback, refuses a second start, and stops" do
    with_viewer_secret(nil) do
      bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Viewer")
      url = bot.start_viewer.not_nil!
      begin
        url.should contain("127.0.0.1")
        expect_raises(Exception, "Viewer already started") { bot.start_viewer }
      ensure
        bot.stop_viewer
      end
      bot.stop_viewer
      bot.start_viewer.should_not be_nil
      bot.stop_viewer
    end
  end

  it "pairs only with the operator's secret from the environment" do
    secret = "0123456789abcdef" * 4
    with_viewer_secret(secret) do
      bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Viewer")
      url = bot.start_viewer.not_nil!
      begin
        pair_status(url, "f" * 64).should eq(HTTP::Status::UNAUTHORIZED)
        pair_status(url, secret).should eq(HTTP::Status::OK)
      ensure
        bot.stop_viewer
      end
    end
  end

  it "rejects an invalid environment secret without echoing it" do
    with_viewer_secret("Not-A-Secret") do
      bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Viewer")
      error = expect_raises(ArgumentError) { bot.start_viewer }
      error.message.not_nil!.should_not contain("Not-A-Secret")
    end
  end

  it "raises for an invalid port" do
    with_viewer_secret(nil) do
      bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Viewer")
      expect_raises(ArgumentError) { bot.start_viewer(port: 0) }
    end
  end

  it "never permits takeover or grants manual control" do
    with_viewer_secret(nil) do
      bot = Rosegold::CivMC::Bot.new("localhost:25565", offline: "Viewer")
      bot.start_viewer.not_nil!
      begin
        client = bot.test_client
        client.manual_control.host_available?.should be_true
        client.intervention.permitted?.should be_false
        client.intervention.can_take_over?.should be_false
        client.intervention.request_takeover.should be_nil
        client.manual_control.granted?.should be_false
      ensure
        bot.stop_viewer
      end
    end
  end
end
