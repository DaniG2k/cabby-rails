# Changelog

## 0.1.0 (unreleased)

- The HTTP RPC endpoint, `mount Cabby::Rails::RPC => "/_cabby"`: Cabby calls it to run the app's
  `ApplicationCable::Connection` and channels (connect, subscribe, perform, unsubscribe,
  disconnect).
- `Cabby.configure` with `secret` and `http_rpc_secret` (`CABBY_SECRET`, `CABBY_HTTP_RPC_SECRET`);
  the RPC bearer is derived from the secret the way the server derives it.
- `state_attr_accessor` on connections and channels, kept by the server between calls.
- A rejected subscription starts no streams.
