# cabby-rails: design note

A pure-Ruby Rails integration for [Cabby](https://cabbyhq.com): no gRPC, no native extensions,
no other integration gem underneath. A Rails app adopts Cabby with Cabby's own names:
`adapter: cabby`, `/_cabby`, `config/cabby.yml`, `CABBY_*`.

Everything below was checked against the Cabby server source (0.5.3): `crates/cabby-server/src/rpc/http.rs`,
`rpc/mod.rs`, `crates/cabby-core/proto/rpc.proto`, `crates/cabby-core/src/protocol.rs`,
`crates/cabby-core/src/utils/message_verifier.rs`, `crates/cabby-server/src/broadcast.rs` and
`postgres/broadcast.rs`.

## 1. The HTTP RPC contract (what Cabby sends, what it expects back)

Cabby started with `--rpc_host=http://app.example/_cabby` calls:

| Call | Request | Answer |
|---|---|---|
| `POST /_cabby/connect` | `{"env": Env}` | `{"status", "identifiers", "transmissions", "error_msg", "env": {"cstate"}}` |
| `POST /_cabby/command` | `{"command", "identifier", "connection_identifiers", "data", "env": Env}` | `{"status", "disconnect", "stop_streams", "streams", "stopped_streams", "transmissions", "error_msg", "env": {"cstate", "istate"}, "presence"}` |
| `POST /_cabby/disconnect` | `{"identifiers", "subscriptions": [...], "env": Env}` | `{"status", "error_msg"}` |

- `Content-Type: application/json`. Keys are snake_case; the server leaves empty values out of a
  request, so every key is optional when reading. Unknown keys in an answer are ignored and
  `null` counts as unset.
- `Env` is `{"url", "headers": {name => value}, "cstate": {k => v}, "istate": {k => v}}`. For a
  command, `istate` is the state of that channel. For a disconnect, `istate` maps each
  subscription identifier to the JSON of its state.
- `status` is an integer: `0` error, `1` success, `2` failure. Anything else reads as an error.
- `command` is `subscribe`, `unsubscribe` or `message` (`data` is the JSON string the client sent).
- `transmissions` are the JSON strings to send to the client, in order.
- `identifiers` is an opaque string the server hands back as `connection_identifiers` /
  `identifiers`; the gem chooses its format (section 3).
- Headers: `Authorization: Bearer <secret>` when a secret is configured, and one
  `x-anycable-meta-<key>` header per metadata pair. Today those are `sid` (the session id) and
  `protov`. The gem reads `x-cabby-meta-<key>` first and falls back to `x-anycable-meta-<key>`.
- HTTP statuses the server understands: `200` (decode the answer), `401` (not authenticated),
  `400`/`422` (invalid argument), anything else (unknown error). Application-level outcomes
  (a rejected connection, a rejected subscription, an exception in a channel) are `200` with a
  status in the body.
- There is no field for a "disconnect interest" in this contract: for sessions authenticated over
  RPC the server calls `/disconnect` according to its own `--disconnect_mode` (`auto` calls it).
  The gem always answers `/disconnect`; an app that needs no disconnect callbacks runs Cabby with
  `--disconnect_mode=never`.

### Secrets

| Purpose | Explicit setting | Derived when only the application secret is set |
|---|---|---|
| RPC bearer | `http_rpc_secret` (`CABBY_HTTP_RPC_SECRET`, server `--http_rpc_secret`) | lowercase hex of `HMAC-SHA256(key: secret, message: "rpc-cable")` |
| Broadcast bearer | `broadcast_key` (`CABBY_BROADCAST_KEY`, server `--broadcast_key`) | lowercase hex of `HMAC-SHA256(key: secret, message: "broadcast-cable")` |
| Signed stream names | `streams_secret` | the application secret itself |

A signed stream name is `Base64(JSON(name)) + "--" + hex(HMAC-SHA256(key, Base64 part))`, the
format of `ActiveSupport::MessageVerifier` with SHA256 and JSON.

The endpoint compares the bearer with `ActiveSupport::SecurityUtils.secure_compare`. With a
secret configured, a missing or wrong bearer is `401`. With no secret at all it answers only
outside production; in production it is `401` and the boot log says why (decision to confirm:
an open RPC endpoint lets anyone act as any user).

## 2. Layout

```
lib/cabby-rails.rb                      # entry point
lib/cabby.rb                            # Cabby.config, Cabby.configure, Cabby.sign_stream, Cabby.broadcast
lib/cabby/config.rb                     # config/cabby.yml (per environment, ERB) < CABBY_* < configure block
lib/cabby/secrets.rb                    # the two derivations above
lib/cabby/signed_streams.rb             # sign / verify stream names
lib/cabby/rails/engine.rb               # Railtie: config, adapter, Turbo wiring, generator
lib/cabby/rails/rpc.rb                  # the Rack app mounted at /_cabby (routing, auth, JSON)
lib/cabby/rails/rpc/{connect,command,disconnect}.rb
lib/cabby/rails/rpc/server.rb           # what a connection sees as its server (see section 3)
lib/cabby/rails/rpc/socket.rb           # collects transmissions, carries the request env
lib/cabby/rails/identifiers.rb          # identifiers <-> string
lib/cabby/rails/state.rb                # cstate / istate accessors for connections and channels
lib/cabby/broadcast/{http,postgres,redis,nats}.rb
lib/action_cable/subscription_adapter/cabby.rb
lib/cabby/rails/turbo.rb
lib/generators/cabby/setup/setup_generator.rb (+ templates)
test/ (unit), test/dummy (a Rails app), test/integration (a real cabby binary)
```

## 3. Bridging to ApplicationCable::Connection and ApplicationCable::Channel

Each RPC call builds a real `ApplicationCable::Connection` and, for commands, the real channel,
runs the app's own code, and reports what it did. Nothing in Action Cable is patched: the
connection is given a server object of the gem's (`Cabby::Rails::RPC::Server`) that answers what
connections and channels ask a server for:

- `pubsub`: a recorder. `subscribe(stream, handler, success)` notes the stream and calls
  `success`, which is what makes a channel send its confirmation; `unsubscribe` notes a stopped
  stream. So `stream_from`, `stream_for`, `stop_stream_from`, `stop_stream_for` and
  `stop_all_streams` run unchanged and end up in `streams`, `stopped_streams` and `stop_streams`.
- `event_loop` and `worker_pool`: run the block or the method at once, in the calling thread.
- `config`, `logger`, `mutex`: the app's.
- The connection's socket collects every `transmit` (welcome, confirmations, rejections, the
  channel's own messages) as the answer's `transmissions`.

Per call:

- **connect**: a Rack env from `env.url` and `env.headers` (cookies included, so signed and
  encrypted cookies and the session work), `connect` is run; `reject_unauthorized_connection`
  answers failure with the disconnect message; success answers the serialized identifiers and
  the welcome message.
- **command**: identifiers are restored, the connection's `cstate` and the channel's `istate`
  are loaded, then `subscribe` runs `subscribed`, `unsubscribe` runs `unsubscribed`, `message`
  runs the action. The answer carries streams, transmissions and state changes.
  **A rejected subscription starts no streams**: the answer is failure with `streams: []` and
  `stop_streams: true`, whatever the channel did before `reject`.
- **disconnect**: identifiers and states are restored, each subscription's `unsubscribed` runs,
  then the connection's `disconnect`.
- An exception raised by app code answers status `0` with the message and is reported through
  the Rails error reporter; the HTTP status stays `200`.

Identifiers are serialized as a JSON object: records as GlobalID strings, everything else as
JSON. State lives on the server between calls, so a channel instance does not outlive a call:
values to keep are declared (`state_attr_accessor :room_id` on a channel for `istate`, on the
connection for `cstate`). Periodic timers (`periodically`) need a long-lived process and are
not run; the gem warns once per channel class that declares one.

## 4. Broadcasting

`ActionCable::SubscriptionAdapter::Cabby` (`adapter: cabby` in `config/cable.yml`) implements
`broadcast(stream, payload)`; `subscribe` and `unsubscribe` are not used in this model. The
payload every adapter sends is the server's broadcast JSON: `{"stream": name, "data": payload}`,
with `"meta"` when options are given. `ActionCable.server.remote_connections` disconnects go out
as `{"command": "disconnect", "payload": {"identifier": ..., "reconnect": ...}}`.

- **http** (default): `POST <broadcast_url>` (default `http://localhost:8090/_broadcast`; with a
  key the server serves it on its main port), `Authorization: Bearer <broadcast key>`,
  persistent connections, short open and read timeouts, one retry on a stale connection.
- **postgres**: `INSERT INTO <prefix>broadcasts (payload) VALUES ($1)` on
  `ActiveRecord::Base.connection`, so a broadcast inside a transaction is sent only if it commits.
- **redis**, **nats**: loaded only when the app already has the client gem; channel and subject
  default to the server's.

## 5. Configuration, Turbo, generator

- `config/cabby.yml` (per environment), then `CABBY_SECRET`, `CABBY_BROADCAST_KEY`,
  `CABBY_BROADCAST_URL`, `CABBY_HTTP_RPC_SECRET`, `CABBY_URL`, then `Cabby.configure { |c| ... }`.
- `Cabby.sign_stream(name)` and the matching verifier.
- Turbo: `turbo_stream_from` and `broadcast_*_to` work through the adapter with no setup. With
  `turbo_streams_secret` (or the application secret) set, the gem gives Turbo the same verifier
  key as the server's `--turbo_streams`, so the server can check a signed stream name itself
  without an RPC call.
- `bin/rails g cabby:setup` writes `config/cabby.yml`, sets `adapter: cabby` in
  `config/cable.yml`, mounts `/_cabby` in `config/routes.rb`, and prints the `cabby` command
  that matches.

## 6. Tests

Minitest. Unit tests for the Rack app, auth, secrets, signing, each handler and each broadcast
adapter; a dummy Rails app for cookies, channels and Turbo; the generator; and an end-to-end
test that boots the dummy app and a real `cabby` binary (`CABBY_BIN`, skipped when missing) and
drives WebSocket clients through connect, subscribe, broadcast, perform, reject and disconnect.
Ruby 3.2+, Rails 7.2 and 8.x.
