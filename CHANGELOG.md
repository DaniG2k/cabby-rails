# Changelog

## 0.1.0 (unreleased)

- The HTTP RPC endpoint, `mount Cabby::Rails::RPC => "/_cabby"`: Cabby calls it to run the app's
  `ApplicationCable::Connection` and channels (connect, subscribe, perform, unsubscribe,
  disconnect).
- `Cabby.configure` with `secret` and `http_rpc_secret` (`CABBY_SECRET`, `CABBY_HTTP_RPC_SECRET`);
  the RPC bearer is derived from the secret the way the server derives it.
- `state_attr_accessor` on connections and channels, kept by the server between calls.
- A rejected subscription starts no streams.
- `adapter: cabby` for Action Cable: `ActionCable.server.broadcast`, `broadcast_to` and
  `remote_connections.where(...).disconnect` reach the server.
- `Cabby.broadcast`, `Cabby.broadcast_batch` and `Cabby.disconnect`, with `exclude_socket:` and
  `Cabby::Rails.current_sid`.
- Broadcasters: HTTP (default), PostgreSQL (delivered only on commit), Redis streams, Redis
  pub/sub and NATS, configured with the server's own variables and defaults.
