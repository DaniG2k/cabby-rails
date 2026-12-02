---
name: cabby-rails
description: Set up, build on, test, deploy and debug cabby-rails, the gem that runs a Rails app's Action Cable connections and channels on the Cabby real-time server. Use when a Gemfile has cabby-rails or the user wants to add Cabby to a Rails app; when writing channels, broadcasts, Turbo Streams (turbo_stream_from, broadcast_*_to), presence, whispers, signed streams or connection tokens in such an app; when deploying Cabby next to a Rails app (Kamal, Docker); and when WebSocket connections fail, subscriptions are rejected or broadcasts do not arrive.
license: MIT
---

# cabby-rails

Cabby holds the WebSocket connections. The app keeps its `ApplicationCable::Connection` and
channels: Cabby calls the app over HTTP (`POST /_cabby/connect`, `/_cabby/command`,
`/_cabby/disconnect`) to run them, and the app sends its broadcasts to Cabby through
`adapter: cabby`. One secret, shared by the app and the server, authenticates both directions.

## Before you change anything

1. `Gemfile.lock`: the `cabby-rails` version. The full reference for that version is the README
   inside the installed gem: `"$(bundle info cabby-rails --path)/README.md"`.
2. `config/cabby.yml`, `config/cable.yml` (`adapter: cabby`) and `config/routes.rb`
   (`mount Cabby::Rails::RPC => "/_cabby"`).
3. How the server runs in development: a `cabby:` line in `Procfile.dev`, `plugin :cabby` in
   `config/puma.rb`, a Docker Compose service, or a command run by hand.
4. `app/channels/application_cable/connection.rb`: the `identified_by` names and how `connect`
   finds the user.
5. `app/channels/**/*_channel.rb`, `turbo_stream_from` in views, and the JavaScript client:
   the `@cabby/web` pins in `config/importmap.rb`, `app/javascript/cabby.js` (from
   `bin/rails g cabby:client`), or `@rails/actioncable`.
6. Deployment files: `config/deploy.yml` (Kamal), `compose.yaml`, `Dockerfile`.

## Rules that hold everywhere

- A connection or channel instance lasts one call. A value a later call needs goes in
  `state_attr_accessor`, not in an instance variable.
- Broadcast what the clients should receive: stream callbacks and custom coders do not run.
- The app and the server get the same secret (`CABBY_SECRET`) and, with Turbo, the same key for
  Turbo Streams names (`CABBY_TURBO_STREAMS_SECRET`). Neither goes in `config/cabby.yml` itself.
- Server settings are flags on the `cabby` command (or their `CABBY_*` variables);
  `bin/cabby --help` lists them all. App settings are in `config/cabby.yml`.
- After a change, run the check in [references/check.md](references/check.md).

## Where to look

| Task | Read |
|---|---|
| Add the gem, run the server in development, settings, the secret | [references/setup.md](references/setup.md) |
| Write or fix a channel: state, what does not work, the checks, presence, whispers | [references/channels.md](references/channels.md) |
| Broadcast from models, controllers and jobs, skip the sender, signed streams, disconnect a user | [references/broadcasting.md](references/broadcasting.md) |
| Who the client is: `connect`, cookies, headers, tokens | [references/identification.md](references/identification.md) |
| Turbo Streams and the browser client `@cabby/web` | [references/frontend.md](references/frontend.md) |
| Production and Kamal | [references/deploy.md](references/deploy.md) |
| The app's own tests | [references/testing.md](references/testing.md) |
| Confirm that it works in development | [references/check.md](references/check.md) |
| Something does not work | [references/troubleshooting.md](references/troubleshooting.md), then [references/check.md](references/check.md) |

Server documentation: <https://docs.cabbyhq.com>.
