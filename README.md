# cabby-rails

The Rails integration for [Cabby](https://cabbyhq.com), the real-time server. Cabby holds the
WebSocket connections and calls your app over HTTP to run your own
`ApplicationCable::Connection` and channels. Pure Ruby, no extra services.

## Install

```ruby
# Gemfile
gem "cabby-rails"
```

## Mount the endpoint

```ruby
# config/routes.rb
mount Cabby::Rails::RPC => "/_cabby"
```

Set the same secret for the app and the server:

```sh
export CABBY_SECRET=$(bin/rails secret)
```

Or in an initializer:

```ruby
Cabby.configure do |c|
  c.secret = Rails.application.credentials.cabby_secret
end
```

With no secret, the endpoint answers only in development and test; outside development and test
it refuses every call.

## Run Cabby

```sh
cabby --secret=$CABBY_SECRET --rpc_host=http://localhost:3000/_cabby
```

Clients connect to `ws://localhost:8080/cable` with the usual Action Cable client. Cabby
forwards the `Cookie` header by default; list any other header `connect` reads:
`--headers=cookie,x-tenant`.

## Broadcasting

```yaml
# config/cable.yml
production:
  adapter: cabby
```

`ActionCable.server.broadcast`, `broadcast_to` and
`ActionCable.server.remote_connections.where(current_user: user).disconnect` then reach Cabby
(`where` takes every identifier the connection declares, `nil` included, as in Action Cable).
From anywhere in the app:

```ruby
Cabby.broadcast("chat_#{room.id}", { text: "hi" })
Cabby.broadcast("chat_#{room.id}", { text: "hi" }, exclude_socket: Cabby::Rails.current_sid) # not the sender
```

| `CABBY_BROADCAST_ADAPTER` | Run Cabby with | Needs |
|---|---|---|
| `http` (default) | `--broadcast_adapter=http` | nothing |
| `postgres` | `--broadcast_adapter=postgres --postgres_url=...` | Active Record on PostgreSQL; delivered only if the transaction commits |
| `redisx` | `--broadcast_adapter=redisx` | `redis-client` or `redis` |
| `redis` | `--broadcast_adapter=redis` | `redis-client` or `redis` |
| `nats` | `--broadcast_adapter=nats` | `nats-pure` |

The app reads the same variables as the server (`CABBY_BROADCAST_KEY`, `CABBY_REDIS_URL`,
`CABBY_NATS_SERVERS`, `CABBY_POSTGRES_SCHEMA`, ...), with the server's defaults.
`CABBY_BROADCAST_URL` defaults to `http://localhost:8080/_broadcast` when a secret or broadcast
key is set, `http://localhost:8090/_broadcast` otherwise.

## Channels

Channels and connections run unchanged. A channel instance lives for one call, so values to keep
between calls are declared:

```ruby
class ChatChannel < ApplicationCable::Channel
  state_attr_accessor :room

  def subscribed
    self.room = Room.find(params[:id])
    stream_for room
  end
end
```

`periodically` timers are not run.

## Development

```sh
bundle exec rake                                    # tests, then RuboCop
BUNDLE_GEMFILE=gemfiles/rails_7_2.gemfile bundle exec rake
```

The end-to-end tests run a real `cabby` binary: set `CABBY_BIN` to its path (they are skipped
without one).

## License

MIT
