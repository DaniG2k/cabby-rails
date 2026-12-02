# Deploying

Two processes: the app, and the Cabby server next to it. `bin/cabby` and `plugin :cabby` are for
development; in production run the Docker image `ghcr.io/danig2k/cabby:0.5.11` (the version
`Cabby::Rails::SERVER_VERSION` names) or an installed `cabby`.

| | What to set |
|---|---|
| Secret | The same `CABBY_SECRET` in the app and the server; with Turbo, the same `CABBY_TURBO_STREAMS_SECRET` too |
| RPC | The server's `--rpc_host` (`CABBY_RPC_HOST`): `<the app's URL>/_cabby`, reachable from the server |
| WebSocket URL | The app's `url` setting or `CABBY_URL`: `wss://<Cabby's public host>/cable` |
| Broadcasts | The server's `--broadcast_adapter` matching the app's `broadcast_adapter`; with HTTP, `--http_broadcast_port` keeps them off the public port, and the app's `broadcast_url` points at it |
| Turbo | `--turbo_streams` (`CABBY_TURBO_STREAMS: true`) when the app uses Turbo, with `CABBY_TURBO_STREAMS_SECRET` |
| Origins | `--allowed_origins` (`CABBY_ALLOWED_ORIGINS`): the hosts of the pages that connect |
| History, presence | `--broker` when clients should catch up after a reconnect, or for presence |
| Health check | `GET /health` on the server's port: `200` |
| Headers | `--headers=cookie,...` when `connect` reads more than cookies |

Outside development and test, the app refuses every RPC call when it has no secret.

## Kamal accessory

```yaml
# config/deploy.yml
service: myapp

env:
  secret:                               # the app's containers
    - CABBY_SECRET
    - CABBY_TURBO_STREAMS_SECRET        # with Turbo

accessories:
  cabby:
    image: ghcr.io/danig2k/cabby:0.5.11
    host: 192.168.0.1                   # a host of the web role, or one of its own
    port: "8080:8080"                   # WebSocket /cable and /health; put TLS in front
    env:
      clear:
        CABBY_RPC_HOST: "https://app.example.com/_cabby"   # the app's public URL
        CABBY_ALLOWED_ORIGINS: "app.example.com"
        CABBY_BROADCAST_ADAPTER: http
        CABBY_HTTP_BROADCAST_PORT: 8090                    # broadcasts stay on Kamal's Docker network
        CABBY_TURBO_STREAMS: true
      secret:
        - CABBY_SECRET
        - CABBY_TURBO_STREAMS_SECRET    # the same as the app's
```

```sh
# .kamal/secrets
CABBY_SECRET=$CABBY_SECRET
CABBY_TURBO_STREAMS_SECRET=$CABBY_TURBO_STREAMS_SECRET
```

```yaml
# config/cabby.yml
production:
  <<: *default
  url: wss://cable.example.com/cable
  broadcast_url: http://myapp-cabby:8090/_broadcast   # the accessory's container: <service>-<accessory>
```

```sh
kamal accessory boot cabby      # first time
kamal accessory logs cabby
kamal accessory reboot cabby    # restarts Cabby: every client reconnects
```

- RPC goes through the app's public URL: Kamal's app containers have no fixed name.
- Kamal's Docker network is per host. With Cabby on another host, publish 8090 on a private
  address only and put that address in `broadcast_url`.
- Without `CABBY_HTTP_BROADCAST_PORT`, a server with a secret takes broadcasts on its main
  port, the published 8080 (still checked against the broadcast key).
- The image's health check reads the port from `CABBY_PORT`: change the port with that
  variable, not `--port`.
- Deploying the app leaves the accessory running, so clients stay connected.
- For `wss://`, put a TLS proxy in front of port 8080 that passes the WebSocket `Upgrade` and
  `Connection` headers on.

In the accessory's log after a boot:

```cabby-log
INF Accept broadcast requests at http://0.0.0.0:8090/_broadcast (authorization required)
INF Handle WebSocket connections at http://0.0.0.0:8080/cable
```

More hosts (Docker Compose, Fly.io, proxies, open file limits): <https://docs.cabbyhq.com/deploy>.
