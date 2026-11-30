# Testing an app that uses the gem

The app's tests need no Cabby server. `bin/rails g cabby:setup` leaves `test: adapter: test` in
`config/cable.yml`, so Action Cable's test helpers work as before.

## Setup

```ruby
# config/environments/test.rb: channel code that does not work on Cabby fails in tests
require "cabby/rails/compatibility"
```

```ruby
# test/test_helper.rb, after require "rails/test_help": a secret for tokens and signed stream
# names, when CABBY_SECRET is not set where the tests run
Cabby.configure { |config| config.secret = "test-secret" }
```

## Channels

```ruby
class ChatChannelTest < ActionCable::Channel::TestCase
  test "subscribes, joins presence, speaks to the others" do
    stub_connection current_user: "alice"
    subscribe room: "lobby"

    assert_predicate subscription, :confirmed?
    assert_has_stream "chat_lobby"
    assert_equal({ type: "join", id: "alice", info: '{"name":"alice"}' }, subscription.cabby_presence)
    assert_broadcast_on("chat_lobby", { text: "hi", from: "alice" }) { perform :speak, text: "hi" }
  end
end
```

- `state_attr_accessor`, `whisper: true` (the stream starts as usual) and `join_presence` work
  in channel tests.
- `subscription.cabby_presence` is the call's last presence event: `type`, `id` (a string) and
  `info` (encoded as JSON); `nil` when the call neither joined nor left.
- `to_others:` and `exclude_socket:` are accepted by the test adapter; the broadcast is recorded
  as usual.
- With the runtime checks loaded, the channel under test forgets its instance variables between
  calls, as on Cabby, and the call that reads one raises `Cabby::CompatibilityError`:

  ```ruby
  assert_raises(Cabby::CompatibilityError) { perform :speak, text: "hi" }
  ```

## Connections, tokens, helpers

- `ActionCable::Connection::TestCase` tests of `connect` run as before.
- `Cabby.jwt`, `Cabby.sign_stream` and the view helpers need the secret above. In an
  `ActionView::TestCase`, call the helpers on `view`:

  ```ruby
  assert_equal "room-1", Cabby.verify_stream(view.cabby_signed_stream_name("room-1"))
  assert_match(/<meta name="cabby-token"/, view.cabby_token_meta_tag(current_user: "alice"))
  ```

## The cops, in CI

```sh
bundle exec rubocop -r cabby/rails/rubocop --only Cabby
```

To try the whole path (a client, the server and the app) in development: [check.md](check.md).
