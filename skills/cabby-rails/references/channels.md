# Channels

Each command a client sends (subscribe, an action, unsubscribe) is one HTTP call from Cabby to
`/_cabby/command`. For each call the gem builds a new connection and a new channel instance,
runs the app's code, and answers with the streams, transmissions and state. Cabby keeps the
subscription's streams and the declared state between calls.

## A channel

```ruby
class ChatChannel < ApplicationCable::Channel
  state_attr_accessor :room                     # kept by Cabby between calls

  def subscribed
    self.room = params[:room]
    stream_from "chat_#{room}", whisper: true   # takes whispers, and sends them to the others
    join_presence                               # on the first stream this call started
  end

  def speak(data)
    ActionCable.server.broadcast("chat_#{room}", { text: data["text"], from: current_user }, to_others: true)
  end

  def away = leave_presence

  private

  def user_presence_id = current_user           # sent as a string
  def user_presence_info = { name: current_user }
end
```

`to_others: true` skips the client that sent the action: [broadcasting.md](broadcasting.md).

## State: `state_attr_accessor`

- On channels (per subscription) and on connections (per connection).
- Values are JSON. Records are stored as GlobalIDs and loaded when read; a string always reads
  back as a string. A value changed in place (`items << item`) is saved; `nil` removes it.
- A Hash with the key `_cabby_gid` cannot be stored (`ArgumentError`): the gem marks records
  with it.

## What does not work, and what to write instead

| Code | On Cabby | Instead |
|---|---|---|
| An instance variable set in one call and read in a later one | `nil` in the later call | `state_attr_accessor`. Set and read in the same call works (`@room ||= ...` too) |
| `periodically` | Never runs (the gem logs a warning once per channel class) | A job that broadcasts |
| `stream_from` / `stream_for` with a block, a callback or a coder other than `ActiveSupport::JSON` | Not applied: Cabby sends each broadcast to the clients as it is | Broadcast what the clients should receive |
| `transmit` after the call has answered (from a thread) | Lost | `transmit` inside the call, or a broadcast |
| On the connection, an instance variable set in `connect` and read in a channel | `nil` | `identified_by`, or `state_attr_accessor` on the connection |

## The checks

They find the first three rows. Both are opt-in.

RuboCop cops `Cabby/InstanceVariables`, `Cabby/PeriodicTimers` and `Cabby/StreamCallbacks` (the
gem does not load RuboCop; the app's Gemfile must have it):

```sh
bundle exec rubocop -r cabby/rails/rubocop --only Cabby
```

or `require: [cabby/rails/rubocop]` in `.rubocop.yml`. They look at classes whose superclass is
`ActionCable::Channel::Base` or is named `...Channel`, wherever they live.

Runtime checks, on Cabby and in `ActionCable::Channel::TestCase` tests:

```ruby
# config/environments/development.rb and config/environments/test.rb
require "cabby/rails/compatibility"
```

Such code then raises `Cabby::CompatibilityError` where it runs, and a channel in a test stops
keeping its instance variables from one call to the next, as on Cabby. On Cabby the error
reaches the Rails log:

```rails-log
Cabby RPC: Cabby::CompatibilityError: IvarChannel#speak reads @room, which an earlier call set: a channel instance lasts one RPC call. Use `state_attr_accessor`.
```

## Presence

Needs a broker on the server: add `--broker=memory` to the `cabby` command. The member list is
kept per server node.

- `join_presence(stream = nil, id: user_presence_id, info: user_presence_info)`: joins the
  stream's presence set, by default the first stream started in this call; with none it raises
  `ArgumentError`. Define `user_presence_id` and `user_presence_info` in the channel (private
  is fine) to call it with no arguments; without an id it raises `ArgumentError`.
- `leave_presence(id = user_presence_id)`.
- A member the channel joined is the channel's: that client's own `join` and `leave` commands
  change nothing (Cabby 0.5.9 and later). To let a user leave, call `leave_presence` in an action.
- The id is sent as a string; sessions with the same id count once; `info` is any JSON.
- The stream's subscribers, the member included, receive:

  ```json
  {"type":"presence","identifier":"{\"channel\":\"ChatChannel\",\"room\":\"lobby\"}","message":{"id":"alice","info":{"name":"alice"},"type":"join"}}
  ```

  and `"type":"leave"` when a member leaves. A client lists the members with the `presence`
  command (`subscription.presence.info()` in `@cabby/web`).
- Unsubscribing leaves at once. A dropped connection leaves after `--presence_ttl` seconds (15).
  The server keeps a connected member listed only for clients on the extended protocol
  (`@cabby/web`); a `@rails/actioncable` client is dropped after the same time.
- Without a broker nobody joins: the server logs the line below at each join, and the
  `presence` command is answered with `"message":{"type":"error","total":0}`.

  ```cabby-log
  WRN failed to process presence ... err="presence not supported"
  ```

## Whispers

`stream_from name, whisper: true` or `stream_for record, whisper: true`. A client sends

```json
{"command":"whisper","identifier":"{\"channel\":\"ChatChannel\",\"room\":\"lobby\"}","data":{"typing":true}}
```

(`subscription.whisper({ typing: true })` in `@cabby/web`) and the other subscriptions that take
whispers on that stream receive `"message":{"typing":true}`. Cabby does not call the app for a
whisper, does not send it back to its sender, and works with or without a broker.

- One whisper stream per subscription: the last `whisper: true` wins, and stopping that stream
  stops the whispers.
- Without `whisper: true`, Cabby drops the subscription's whispers, and the subscription receives
  none: a channel streaming from the stream without it, or a Turbo Streams subscription to the
  same stream, gets no whispers (Cabby 0.6 and later; 0.5 sent them to every subscriber).
- While 0.5 and 0.6 servers run side by side during an upgrade, start the 0.6 ones with
  `--whisper_compat_0_5`, and remove it once the last 0.5 server is gone.
