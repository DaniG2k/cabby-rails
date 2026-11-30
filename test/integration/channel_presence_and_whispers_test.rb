require "test_helper"
require "securerandom"
require "support/end_to_end"

# Presence and whispers from the app's channels, through a real cabby with the memory broker.
class ChannelPresenceAndWhispersTest < ActiveSupport::TestCase
  include EndToEnd

  ROOM = { channel: "PresenceChannel", room: "lobby" }.to_json.freeze
  TYPING = { channel: "WhisperChannel", room: "lobby", whisper: true }.to_json.freeze
  QUIET = { channel: "WhisperChannel", room: "lobby" }.to_json.freeze
  TTL = 2 # seconds; a connected member on the extended protocol is kept alive every TTL / 2
  ALICE_AND_BOB = [{ "id" => "1", "info" => { "name" => "alice" } },
                   { "id" => "2", "info" => { "name" => "bob" } }].freeze

  setup do
    skip CabbyServer.skip_message unless CabbyServer.bin
    @previous_config = Cabby.config
    @app = AppServer.new.start
    @clients = []
    secret = SecureRandom.hex(16)
    @cabby = CabbyServer.new("--rpc_host=#{@app.rpc_url}", "--secret=#{secret}", "--broker=memory",
                             "--presence_ttl=#{TTL}").start
    Cabby.config = Cabby::Config.new("CABBY_SECRET" => secret)
  end

  teardown do
    @clients&.each(&:close)
    @cabby&.stop
    @app&.stop
    Cabby.config = @previous_config if @previous_config
  end

  test "a join reaches every member, presence lists them, a leave reaches every member" do
    alice = member(user_id: 1)
    bob = member(user_id: 2)

    assert_equal joined(2, "bob"), alice.receive

    alice.send_command("presence", ROOM)
    info = alice.receive

    assert_equal({ "type" => "info", "total" => 2 }, info["message"].except("records"))
    assert_equal ALICE_AND_BOB, records(info)

    bob.perform(ROOM, "leave")

    assert_equal left(2), alice.receive
    assert_equal left(2), bob.receive
  end

  test "a member the channel joined is not changed by the client's own join and leave" do
    skip "needs Cabby 0.5.9 or later" if Gem::Version.new(CabbyServer.version) < Gem::Version.new("0.5.9")
    alice = member(user_id: 1)
    bob = member(user_id: 2)
    alice.receive # bob's join

    bob.send_command("leave", ROOM)
    bob.join(ROOM, "2", { name: "someone else" })

    assert_empty alice.drain, "nothing is announced"
    alice.send_command("presence", ROOM)

    assert_equal ALICE_AND_BOB, records(alice.receive)
  end

  test "a second session with the same id adds nobody, and leaving from it removes nobody" do
    first = member(user_id: 1)
    second = connect(protocol: WsClient::EXTENDED_PROTOCOL, user_id: 1)
    second.subscribe(ROOM)

    assert_equal "confirm_subscription", second.receive&.fetch("type")

    second.perform(ROOM, "leave")
    first.send_command("presence", ROOM)

    assert_equal({ "type" => "info", "total" => 1, "records" => [{ "id" => "1", "info" => { "name" => "alice" } }] },
                 first.receive["message"])
    assert_equal [], second.drain
  end

  test "unsubscribing leaves at once" do
    alice = member(user_id: 1)
    bob = member(user_id: 2)
    alice.receive

    bob.send_command("unsubscribe", ROOM)

    assert_equal left(2), alice.receive(timeout: TTL * 0.75)
  end

  test "a dropped connection leaves after the presence TTL" do
    alice = member(user_id: 1)
    bob = member(user_id: 2)
    alice.receive

    bob.close

    assert_nil alice.receive(timeout: TTL * 0.75), "still a member within the TTL"
    assert_equal left(2), alice.receive
  end

  test "a member on the plain protocol is not kept alive: it leaves after the presence TTL" do
    alice = member(user_id: 1)
    member(user_id: 2, protocol: WsClient::PROTOCOL)
    alice.receive

    assert_equal left(2), alice.receive
  end

  test "a whisper reaches the other subscribers, not the sender" do
    alice = subscribed_client(TYPING, user_id: 1)
    bob = subscribed_client(TYPING, user_id: 2)

    alice.whisper(TYPING, { typing: "alice" })

    assert_equal({ "identifier" => TYPING, "message" => { "typing" => "alice" } }, bob.receive)
    assert_equal [], alice.drain
  end

  test "without whisper: true a whisper reaches nobody" do
    alice = subscribed_client(QUIET, user_id: 1)
    bob = subscribed_client(QUIET, user_id: 2)

    alice.whisper(QUIET, { typing: "alice" })

    assert_equal [], bob.drain
    assert_equal [], alice.drain
  end

  private

  # Subscribed to the room, with its own join received. The server keeps the presence of a
  # connected member alive on the extended protocol only.
  def member(user_id:, protocol: WsClient::EXTENDED_PROTOCOL)
    client = subscribed_client(ROOM, protocol: protocol, user_id: user_id)

    assert_equal joined(user_id, User::NAMES.fetch(user_id)), client.receive
    client
  end

  # The members a `presence` answer lists, by id.
  def records(answer) = answer["message"]["records"].sort_by { |record| record["id"] }

  def joined(id, name) = presence("type" => "join", "id" => id.to_s, "info" => { "name" => name })

  def left(id) = presence("type" => "leave", "id" => id.to_s)

  def presence(message) = { "type" => "presence", "identifier" => ROOM, "message" => message }
end
