# Turbo and the browser client

## Turbo Streams

`turbo_stream_from` and Turbo's broadcasts work with no change: subscriptions go to the app's
`Turbo::StreamsChannel`, broadcasts through `adapter: cabby`.

With a secret configured, the gem gives Turbo the key the server's `--turbo_streams` verifies
with (`turbo_streams_secret`, else `streams_secret`, else `secret`). Run the server with
`--turbo_streams` (the generator adds it when Turbo is loaded) and Cabby confirms Turbo
subscriptions itself, with no call to the app.

| The app | Then |
|---|---|
| Sets `config.turbo.signed_stream_verifier_key` itself | The gem keeps it: give the server that key with `--turbo_streams_secret`, or run it without `--turbo_streams` |
| Sets `Turbo.signed_stream_verifier_key` after boot | The server's key no longer matches and Cabby rejects those subscriptions |
| Wants Turbo's key left alone | `turbo_streams: false` in `config/cabby.yml` (then run the server without `--turbo_streams`, or with `--turbo_streams_secret` set to Turbo's key) |

Turbo keeps its own client; it needs `action_cable_meta_tag` (or
`action_cable_with_jwt_meta_tag`) in the layout to find the server.

## `@cabby/web`

The gem carries Cabby's browser client, `@cabby/web` 0.2.0, as an asset
(`app/assets/javascripts/cabby-web.min.js`; its first line names the version). With import maps, `bin/rails g cabby:setup` pins it, and
there is nothing to install. An app with a JavaScript bundler installs it with the
`npm install` command the generator prints. `@rails/actioncable` keeps working too.

```erb
<%= action_cable_meta_tag %>
```

```js
import { createClient } from "@cabby/web";

const url = document.querySelector('meta[name="action-cable-url"]')?.content ?? "/cable";
const cabby = createClient(url);
const chat = cabby.channel("ChatChannel", { room: "lobby" });

chat.on("message", (data) => console.log(data));
chat.on("presence", ({ type, id, info }) => console.log(type, id, info));   // join and leave
await chat.ready();                                                         // confirmed
chat.perform("speak", { text: "hi" });
chat.whisper({ typing: true });
const { total, records } = await chat.presence.info();                      // the members
```

| Need | Client code |
|---|---|
| A signed stream ([broadcasting.md](broadcasting.md)) | `cabby.signedStream(name)` |
| A Turbo stream name | `cabby.turboStream(signed)` |
| Rejected subscriptions | `chat.on("reject", ...)` |
| Connection state | `cabby.on("connect", ({ restored }) => ...)`, `cabby.on("disconnect", ({ reason, willReconnect }) => ...)` |
| Messages missed during a short disconnect | Nothing in the page; the server needs a broker (`--broker=memory`); `chat.on("history", ({ ok }) => ...)` says whether it worked |

### Tokens

With `action_cable_with_jwt_meta_tag` the URL already carries the token. Or pass it as the
`token` option (the client sends it as a WebSocket subprotocol, which wins over a `jid` in the
URL):

```js
const token = document.querySelector('meta[name="cabby-token"]')?.content;
const cabby = createClient(url, { token });
```

To get a new token when the server answers `token_expired`, give the client `refreshToken`:
`tokenFromPage()` loads the current page again in the background (with its cookies, not from
the cache) and reads the new token from its `cabby-token` meta tag, else from the `jid` in its
`action-cable-url` meta tag.

```js
import { createClient, tokenFromPage } from "@cabby/web";

const cabby = createClient(url, { refreshToken: tokenFromPage() });          // token in the URL
const other = createClient(url, { token, refreshToken: tokenFromPage() });   // token in a meta tag
```

- `tokenFromPage({ url, param })`: another page to load, and the query parameter when the app
  changed `jwt_param`.
- `token` may also be a function returning a token or a promise of one, called before each
  connection attempt; it is asked again after `token_expired` too.
- With neither, the client stays closed after `token_expired`.

### `X-Socket-ID`, for `to_others: true`

`cabby.sessionId` is the session id `to_others:` and `exclude_socket:` skip. It is set once the
client is connected and can change after a reconnect, so read it for each request:

```js
// Turbo's requests (links, forms)
document.addEventListener("turbo:before-fetch-request", (event) => {
  if (cabby.sessionId) event.detail.fetchOptions.headers["X-Socket-ID"] = cabby.sessionId;
});

// the page's own fetch calls
fetch("/messages", { method: "POST", headers: { "X-Socket-ID": cabby.sessionId ?? "" }, body });
```

The id names this client's connection, so what is skipped is this client's own subscriptions. A
`turbo_stream_from` tag subscribes through Turbo's own connection, which has no id to send: a
Turbo broadcast still reaches the page that made the request there.
