# Mist HTTP & WebSocket Server

## HTTP Server

```gleam
import mist
import gleam/http/request.{type Request}
import gleam/http/response.{type Response}
import gleam/bytes_tree

fn handle_request(req: Request(mist.Connection)) -> Response(mist.ResponseData) {
  case request.path_segments(req) {
    [] -> serve_html()
    ["ws"] -> handle_websocket(req)
    ["static", ..rest] -> serve_static(rest)
    ["api", "hello"] -> handle_api_hello(req)
    _ -> not_found()
  }
}

fn serve_html() -> Response(mist.ResponseData) {
  response.new(200)
  |> response.set_header("content-type", "text/html")
  |> response.set_body(mist.Bytes(bytes_tree.from_string(html)))
}

pub fn main() {
  let assert Ok(_) =
    mist.new(handle_request)
    |> mist.port(8000)
    |> mist.start

  process.sleep_forever()
}
```

## WebSocket Server

```gleam
pub fn upgrade(req, tableau_subject) -> Response(mist.ResponseData) {
  let client_id = client_id.new()

  mist.websocket(
    request: req,
    on_init: fn(conn) { init(conn, client_id, tableau_subject) },
    on_close: fn(state) { close(state) },
    handler: handle_message,
  )
}

fn init(_conn, client_id, tableau_subject) {
  let self = process.new_subject()
  process.send(tableau_subject, RegisterClient(client_id, self))

  let selector =
    process.new_selector()
    |> process.select(for: self)

  let state = WebSocketState(client_id: client_id, tableau: tableau_subject)
  // CRITICAL: Always return Some(selector) to receive custom messages
  #(state, option.Some(selector))
}

fn handle_message(state, msg, conn) {
  case msg {
    mist.Text(text) -> {
      // Handle client message
      mist.continue(state)
    }
    mist.Custom(broadcast_msg) -> {
      // Handle messages from other processes (via selector)
      let _ = mist.send_text_frame(conn, broadcast_to_json(broadcast_msg))
      mist.continue(state)
    }
    mist.Closed | mist.Shutdown -> mist.stop()
    mist.Binary(_) -> mist.continue(state)
  }
}
```

**Critical rule:** Never access sockets from a different process. The `conn` is only safe to use within the handler function (same process).

## CORS with Mist

Use `cors_builder` middleware:

```gleam
import cors_builder as cors

fn cors_config() -> cors.Cors {
  cors.new()
  |> cors.allow_origin("http://localhost:8000")
  |> cors.allow_method(http.Get)
  |> cors.allow_method(http.Post)
  |> cors.allow_header("content-type")
  |> cors.max_age(86_400)
}

fn handle_request(req, ctx) {
  use req <- cors.mist_middleware(req, cors_config())
  // ... route the request
}
```

## Project Structure (Monorepo)

For full-stack apps, use separate projects per target:

```
myapp/
├── flake.nix          # Nix dev environment
├── Makefile           # Build orchestration
├── db/
│   ├── migrations/
│   └── schema.sql
├── client/            # target: javascript
│   ├── gleam.toml
│   ├── src/
│   └── test/
└── server/            # target: erlang
    ├── gleam.toml
    ├── static/        # Client build output
    ├── src/
    │   └── sql/       # SQL queries for squirrel
    └── test/
```

## Build Commands

```bash
# Download dependencies
cd client && gleam deps download
cd server && gleam deps download

# Build client (outputs JavaScript)
cd client && gleam run -m lustre/dev build client --outdir=../server/static

# Build server
cd server && gleam build

# Run server
cd server && gleam run

# Run tests
cd server && gleam test
cd client && gleam test

# Regenerate SQL bindings
cd server && gleam run -m squirrel
```

## Makefile Integration

Track dependencies properly for incremental builds:

```makefile
CLIENT_SOURCES := $(shell find client/src -name '*.gleam' -o -name '*.mjs')
SERVER_SOURCES := $(shell find server/src -name '*.gleam')
SQL_SOURCES := $(shell find server/src/sql -name '*.sql')

# Dependency tracking via manifest.toml
deps: client/manifest.toml server/manifest.toml

client/manifest.toml: client/gleam.toml
	cd client && gleam deps download

# Client builds to a real file
client: server/static/client.js

server/static/client.js: $(CLIENT_SOURCES) client/manifest.toml
	cd client && gleam run -m lustre/dev build client --outdir=../server/static

# Server uses sentinel file (gleam build has no single output)
server: server/build/.done

server/build/.done: $(SERVER_SOURCES) server/manifest.toml
	cd server && gleam build
	@touch $@

# Squirrel regeneration
server/src/sql.gleam: $(SQL_SOURCES)
	cd server && gleam run -m squirrel
```
