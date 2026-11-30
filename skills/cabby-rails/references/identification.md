# Identifying clients

Two ways, and an app can use both: the app's own `connect`, called by Cabby for each new
connection, or a signed token that Cabby checks itself.

## The app's `connect`

Cabby calls `POST /_cabby/connect`; the gem runs `ApplicationCable::Connection#connect` inside
the app's middleware, so cookies (signed and encrypted) and the session work as in Action Cable.

- Cabby forwards only the `Cookie` header. For any other header `connect` reads, list it on the
  server: `--headers=cookie,x-tenant`.
- The browser sends cookies only to hosts they belong to. When Cabby has a host of its own
  (`cable.example.com`), give the session cookie a domain both hosts share, for example
  `config.session_store :cookie_store, key: "_myapp_session", domain: :all`.
- `reject_unauthorized_connection` closes the connection after
  `{"type":"disconnect","reason":"unauthorized","reconnect":false}`.
- Values for channels come from `identified_by`. An instance variable set in `connect` is gone
  in the channel's calls.

## Tokens: `Cabby.jwt`

Cabby identifies a client from a token in the WebSocket URL without calling `connect`:

```erb
<%# the layout's head, in place of action_cable_meta_tag %>
<%= action_cable_with_jwt_meta_tag(current_user: current_user) %>
<%# => <meta name="action-cable-url" content="ws://localhost:8080/cable?jid=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."> %>

<%# or the token alone, for the browser client's token option %>
<%= cabby_token_meta_tag(current_user: current_user) %>
<%# => <meta name="cabby-token" content="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."> %>
```

```ruby
Cabby.jwt(current_user: user)                    # the token
Cabby.jwt(current_user: user, ttl: 10.minutes)   # default: jwt_ttl, 3600 seconds
```

- Pass the connection's `identified_by` names with the values `connect` would set; channels
  then see the same values. A name the connection does not declare raises `ArgumentError`.
- Cabby verifies with `--jwt_secret`, else `--secret`; the gem signs with `jwt_secret`, else
  `secret`. With neither, `Cabby.jwt` raises `Cabby::ConfigurationError`.
- The token goes in the query parameter `jid` (the `jwt_param` setting, the server's
  `--jwt_param`), or in the `X-JID` header.
- `connect` does not run for a client with a valid token, so nothing else it does happens.
  A client without a token still goes through `connect`; `--enforce_jwt` on the server refuses
  it instead.
- Cabby checks the token when the client connects; an open connection stays open when its token
  expires. An expired token gets `"reason":"token_expired"`, a token signed with another key
  `"reason":"unauthorized"`.
- `action_cable_with_jwt_meta_tag` needs an Action Cable URL (the `url` setting or
  `config.action_cable.url`), else it raises `Cabby::ConfigurationError`.

How the browser client sends a token and gets a new one: [frontend.md](frontend.md).
