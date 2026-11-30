# Broadcasting

With `adapter: cabby` in `config/cable.yml`, everything that broadcasts through Action Cable
reaches Cabby: `ActionCable.server.broadcast`, a channel's `broadcast_to`, Turbo's
`broadcast_*_to` and `broadcasts_to`. Outside Action Cable:

```ruby
Cabby.broadcast("chat_#{room.id}", { text: "hi" })
Cabby.broadcast("chat_#{room.id}", { text: "hi" }, transient: true)    # kept out of the stream's history
Cabby.broadcast_batch([{ stream: "a", data: { n: 1 } }, { stream: "b", data: "two" }])
```

A String is sent as it is; anything else is encoded once as JSON, as Action Cable does. A
refused or failed broadcast raises `Cabby::BroadcastError` (`#status` holds the HTTP status
when there was one).

## How broadcasts reach the server

Set `broadcast_adapter` in `config/cabby.yml` and start the server with the same
`--broadcast_adapter` (the server takes a comma-separated list; the gem uses its first entry).

| `broadcast_adapter` | Choose it when | Server flags | The app needs |
|---|---|---|---|
| `http` (default) | Nothing else is shared between the app and the server | `--broadcast_adapter=http` | nothing |
| `postgres` | A broadcast made in a transaction must go out only if it commits | `--broadcast_adapter=postgres --postgres_url=...` | Active Record on PostgreSQL |
| `redisx` | The app and the server already share Redis | `--broadcast_adapter=redisx` | `redis-client` or `redis` |
| `redis` | An existing Redis pub/sub setup; live only, no history | `--broadcast_adapter=redis` | `redis-client` or `redis` |
| `nats` | The app and the server share NATS | `--broadcast_adapter=nats` | `nats-pure` |

With `http`, the gem posts to `broadcast_url`. Its default follows the server's:
`http://localhost:8080/_broadcast` when a secret or a `broadcast_key` is configured,
`http://localhost:8090/_broadcast` without either. Give the server `--http_broadcast_port` and set
`broadcast_url` to match when broadcasts should stay off the public port
([deploy.md](deploy.md)). A missing client gem raises `Cabby::ConfigurationError` naming the
gem to add.

## To everyone but the sender

```ruby
ActionCable.server.broadcast("chat_#{room.id}", { text: "hi" }, to_others: true)
ChatChannel.broadcast_to(room, { text: "hi" }, to_others: true)
ChatChannel.broadcast_to(room, { text: "hi" }, exclude_socket: socket_id)   # a session id you hold
Cabby.broadcast("chat_#{room.id}", { text: "hi" }, exclude_socket: Cabby::Rails.current_sid)

Cabby::Rails.broadcasting_to_others do       # broadcasts made by code that takes no such option
  Turbo::StreamsChannel.broadcast_remove_to(room, target: message)
end
```

`to_others: true` skips `Cabby::Rails.current_sid`, the session id of the client being served:

| Where the code runs | `Cabby::Rails.current_sid` |
|---|---|
| A channel action (an RPC call) | The session that sent the command |
| A controller or any Rack endpoint | The request's `X-Socket-ID` header (the gem adds a middleware) |
| A job, a console, anywhere else | `nil`: `to_others: true` reaches everyone |

- The browser must send `X-Socket-ID` with its requests: [frontend.md](frontend.md). For a Turbo
  broadcast to leave out the page that made the request, that page must run its
  `turbo_stream_from` tags on `@cabby/web` (`bin/rails g cabby:client`); with Turbo's own
  connection it still receives the broadcast.
- A job does not carry the session id, so Turbo's `broadcast_*_later_to` (and `broadcasts_to`
  in models) reach everyone. Pass the id to the job and use `exclude_socket:` there:

  ```ruby
  NotifyRoomJob.perform_later(room, text, socket_id: Cabby::Rails.current_sid)
  # in the job
  ChatChannel.broadcast_to(room, { text: text }, exclude_socket: socket_id)
  ```

- The options are accepted with every adapter (the `test` adapter too); only `adapter: cabby`
  acts on them.
- The exclusion applies when a broadcast is delivered. A client that reconnects and asks for the
  messages it missed gets them from the server's history, the one it was left out of included:
  give messages an id so the page can tell one it already shows.

## Signed streams: a subscription with no channel

Cabby confirms a subscription to a signed stream name itself, without calling the app:

```ruby
Cabby.sign_stream("room-#{room.id}")     # signed with streams_secret, else secret
Cabby.verify_stream(signed)              # the name, or nil
```

```erb
<%= cabby_signed_stream_name("room-#{room.id}") %>
```

The client subscribes with `{ channel: "$pubsub", signed_stream_name: "..." }`
(`createClient(url).signedStream(name)` in `@cabby/web`), and
`Cabby.broadcast("room-#{room.id}", ...)` reaches it. A name signed with another key is
rejected (`reject_subscription`).

## Disconnecting a user

```ruby
ActionCable.server.remote_connections.where(current_user: user).disconnect
```

`where` takes every identifier the connection declares, `nil` included
(`where(current_user: user, tenant: nil)`); a partial set raises Action Cable's
`InvalidIdentifiersError`.
