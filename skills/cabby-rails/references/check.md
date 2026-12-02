# Check that it works (development)

Run from the app's root, in one shell, with the keys exported there: the app, the server and
`bin/rails runner` must all see the same `CABBY_SECRET` (and, with Turbo,
`CABBY_TURBO_STREAMS_SECRET`).

## 1. The server

```sh
bin/cabby --version      # cabby <version> ...: the version bin/cabby pins
```

## 2. Start the app and the server

With `plugin :cabby` (`--development=puma`), in the background, output to a file:

```sh
export CABBY_SECRET=...                                   # the app's secret
export CABBY_TURBO_STREAMS_SECRET=...                     # with Turbo: the app's Turbo Streams key
CABBY_IN_PUMA=1 bin/rails server > tmp/cabby-check.log 2>&1 &
until curl -s -o /dev/null http://localhost:8080/health; do sleep 0.5; done
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/health    # 200
```

With a `cabby:` line in `Procfile.dev`, start `bin/dev` (or `foreman start -f Procfile.dev`)
the same way.

## 3. Read the server's startup lines

```cabby-log
INF Accept broadcast requests at http://localhost:8080/_broadcast (authorization required)
INF RPC controller initialized: http://localhost:3000/_cabby ...
INF Handle WebSocket connections at http://localhost:8080/cable
```

- `RPC controller initialized` names the app's endpoint: it must be the app's address with
  `/_cabby`.
- `(authorization required)` on port 8080: the server has a secret. Port 8090 with
  `(no authorization)` means it has none, and the app's broadcasts (sent to 8080) get HTTP 404.

## 4. A broadcast, end to end

`scripts/watch.mjs` in this skill subscribes to a signed stream and exits 0 at the first
broadcast. It needs Node.js with a global `WebSocket` (`node -e 'console.log(typeof WebSocket)'`
prints `function`).

```sh
SIGNED=$(bin/rails runner 'print Cabby.sign_stream("cabby-check")')
node <this skill>/scripts/watch.mjs ws://localhost:8080/cable "$SIGNED" &
sleep 3                                              # until it prints "subscribed: broadcast now"
bin/rails runner 'ActionCable.server.broadcast("cabby-check", { ok: true })'
wait $!; echo "exit $?"                              # exit 0
```

It prints (with a broker, the last line also carries the stream, epoch and offset of the message):

```text
{"type":"welcome","sid":"..."}
{"type":"confirm_subscription","identifier":"{\"channel\":\"$pubsub\",\"signed_stream_name\":\"...\"}"}
subscribed: broadcast now
{"identifier":"{\"channel\":\"$pubsub\",\"signed_stream_name\":\"...\"}","message":{"ok":true}}
```

Exit 1 with `no broadcast within 30 s`, `closed: ...`, `could not connect to ...`, a
`reject_subscription` or a `disconnect` line: see below and [troubleshooting.md](troubleshooting.md).

That covers the app's `connect` over RPC with the shared secret (`Started POST
"/_cabby/connect"` in the Rails log), the signed stream key, and a broadcast through
`adapter: cabby`.

When the app's `connect` refuses a client without a session
(`{"type":"disconnect","reason":"unauthorized",...}`), connect with a token for a user the
connection accepts, using its `identified_by` names:

```sh
TOKEN=$(bin/rails runner 'print Cabby.jwt(current_user: User.first)')
node <this skill>/scripts/watch.mjs "ws://localhost:8080/cable?jid=$TOKEN" "$SIGNED" &
```

## 5. Stop

```sh
kill $(cat tmp/pids/server.pid)      # Puma stops; plugin :cabby then stops the server
```
