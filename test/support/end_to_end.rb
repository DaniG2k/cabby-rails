require "support/app_server"
require "support/cabby_server"
require "support/ws_client"

# Clients of a real cabby in front of the dummy app (@cabby and @app), for end-to-end tests.
module EndToEnd
  CHAT = { channel: "ChatChannel", room: "lobby" }.to_json.freeze

  private

  def open_client(cookie: nil, protocol: WsClient::PROTOCOL)
    headers = cookie ? { "Cookie" => cookie } : {}
    WsClient.new(@cabby.ws_url, headers: headers, protocol: protocol).tap { |client| @clients << client }
  end

  def connect(protocol: WsClient::PROTOCOL, **login)
    client = open_client(cookie: login_cookie(**login), protocol: protocol)
    welcome = client.receive

    assert_equal "welcome", welcome&.fetch("type"), "no welcome:\n#{@cabby.log_text}"
    client.sid = welcome["sid"]
    client
  end

  def subscribed_client(identifier = CHAT, protocol: WsClient::PROTOCOL, **login)
    client = connect(protocol: protocol, **login)
    client.subscribe(identifier)

    assert_equal "confirm_subscription", client.receive&.fetch("type")
    client
  end

  def login_cookie(**params)
    response = Net::HTTP.get_response(URI(@app.url("/login?#{params.to_query}")))
    Array(response.get_fields("set-cookie")).map { |c| c.split(";").first }.join("; ")
  end

  # Two clients in the lobby: the one a broadcast will skip, and another.
  def lobby_pair = [subscribed_client(user_id: 1), subscribed_client(user_id: 2)]

  # The block broadcasts `text` to the lobby skipping `excluded` (by its session id): `other`
  # receives it, `excluded` nothing.
  def assert_only_other_receives(excluded, other, text)
    assert_predicate excluded.sid, :present?, "the welcome had no session id"
    yield

    assert_equal({ "text" => text }, other.receive&.fetch("message"), "the other client got nothing")
    sync(excluded)

    assert_empty excluded.drain(window: 0.3), "the excluded client got the broadcast"
  end

  # The server handles a client's commands in order: once the answer to a later command
  # arrives, the streams of the earlier one are active.
  def sync(client)
    client.perform(CHAT, "speak", text: "sync")

    assert_equal "sync", client.receive.dig("message", "text")
  end
end
