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
