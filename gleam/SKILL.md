---
name: gleam
description: Write idiomatic Gleam code for full-stack applications. Covers language fundamentals, JSON handling, OTP actors and supervisors, TOML configuration, Lustre frontend, PostgreSQL with pog/squirrel, Mist HTTP/WebSocket servers, and FFI for Erlang and JavaScript targets.
---

# Gleam Programming Skill

Gleam is a type-safe functional language that compiles to Erlang (BEAM) or JavaScript. It has no null, no exceptions, and exhaustive pattern matching. All errors are values.

## Reference Guides

Detailed reference material is available in separate files:

- [JSON Encoding & Decoding](json.md) - `gleam_json` v3, `gleam/dynamic/decode` v2 API, decoder patterns
- [Processes & OTP Actors](actors.md) - Subjects, Selectors, actors, supervisors, process linking
- [TOML Configuration](toml.md) - `tom` library, path-based access, config loading patterns
- [Lustre Frontend](lustre.md) - TEA pattern, effects, view layer, events, keyed elements
- [PostgreSQL](postgres.md) - pog connection pooling, squirrel code generation, dbmate migrations
- [FFI Patterns](ffi.md) - JavaScript `.mjs` and Erlang `.erl` FFI, type mappings
- [Mist Server & Project Structure](mist.md) - HTTP routing, WebSocket server, monorepo layout, Makefile
- [Testing](testing.md) - gleeunit, qcheck property-based testing, generators

---

## Option Modelling

Use `Option` types to model data that may be absent. Avoid magic strings like `"unknown"` or `"N/A"` as fallback values.

### Prefer Early Returns Over Unwrapping with Defaults

When a missing value means the operation should fail, use `option.to_result` with `use` for clean error propagation:

```gleam
// ❌ Bad: Magic string fallback hides missing data
let actor_id = option.unwrap(msg.actor_id, "unknown")

// ✅ Good: Fail early if required data is missing
use actor_id <- result.try(option.to_result(msg.actor_id, Nil))
```

### Propagate Options Through the System

When data genuinely may or may not exist, keep it as `Option` and handle both cases explicitly at the boundary layer:

```gleam
// ❌ Bad: Unwrap to empty/placeholder string
let content = option.unwrap(msg.data_field, "{}")

// ✅ Good: Keep as Option, let the view handle None
pub type Card {
  Card(content: Option(String))
}

case card.content {
  option.None -> html.text("No data available")
  option.Some(value) -> render_content(value)
}
```

### When Defaults Are Acceptable

Use `option.unwrap` only when a sensible default genuinely exists and the caller doesn't need to distinguish between "value present" and "value absent":

```gleam
let timeout = option.unwrap(config.timeout, 30_000)
```

---

## Language Fundamentals

### Project Setup

```toml
# gleam.toml
name = "myapp"
version = "1.0.0"
target = "erlang"  # or "javascript"

[dependencies]
gleam_stdlib = ">= 0.44.0 and < 2.0.0"

[dev-dependencies]
gleeunit = ">= 1.0.0 and < 2.0.0"
```

Each project has a single target declared in `gleam.toml`. No `@target` annotations are needed in source files when using separate projects per target.

### Types

Gleam has custom types (algebraic data types) with named fields:

```gleam
/// Simple enum
pub type ConnectionStatus {
  Disconnected
  Connecting
  Connected
}

/// Record with named fields
pub type Card {
  Card(
    id: String,
    x: Float,
    y: Float,
    content: String,
    status: CardStatus,
  )
}

/// Sum type with data
pub type CardStatus {
  Idle
  Working(progress: Option(String))
  Error(message: String)
}
```

### Opaque Types

Opaque types hide their constructor, enforcing use through module functions:

```gleam
/// Only this module can construct or destructure a CardId
pub opaque type CardId {
  CardId(uuid: Uuid)
}

pub fn new() -> CardId {
  CardId(uuid: uuid.v7())
}

pub fn to_string(card_id: CardId) -> String {
  uuid.to_string(card_id.uuid)
}

pub fn from_string(str: String) -> Result(CardId, Nil) {
  case uuid.from_string(str) {
    Ok(uuid) -> Ok(CardId(uuid: uuid))
    Error(_) -> Error(Nil)
  }
}
```

### Type Aliases

Re-export types from other modules:

```gleam
pub type ClientCommand =
  tableau_types.ClientCommand
```

### Record Updates

Use `..` to update a record, keeping other fields:

```gleam
let new_state = NoteState(..state, x: x, y: y)
let updated_card = Card(..card, expanded: !card.expanded)
```

### Pattern Matching

```gleam
case message {
  ReportStatus -> {
    broadcast_state(state)
    actor.continue(state)
  }

  UpdatePosition(x, y) -> {
    let new_state = NoteState(..state, x: x, y: y)
    actor.continue(new_state)
  }

  // Ignore fields you don't need
  ReceiveCard(_source_id, _source_subject) -> {
    actor.continue(state)
  }
}
```

### Guards in case expressions

```gleam
case dict.get(model.cards, card_id) {
  Ok(old_card) if old_card.x != new_card.x || old_card.y != new_card.y -> {
    Ok(send_move(old_card))
  }
  _ -> Error(Nil)
}
```

### Pipelines

The pipe operator `|>` threads a value through function calls:

```gleam
let response_json =
  json.object([
    #("message", json.string("Hello")),
  ])
  |> json.to_string

// Pipeline with anonymous functions
result.rows
|> list.map(fn(row) { #(row.id, row) })
|> dict.from_list
```

### Use Expressions

`use` is sugar for callbacks. It converts a function that takes a callback into a flat binding:

```gleam
// Without use:
result.try(get_user(id), fn(user) {
  result.try(get_profile(user), fn(profile) {
    Ok(format(profile))
  })
})

// With use:
use user <- result.try(get_user(id))
use profile <- result.try(get_profile(user))
Ok(format(profile))
```

Common `use` patterns:

```gleam
// Effect callbacks
effect.from(fn(dispatch) {
  // ... side effects here
})

// Decoder fields (see JSON reference)
use name <- decode.field("name", decode.string)
use age <- decode.field("age", decode.int)
decode.success(Person(name, age))

// Property-based testing
use cards <- qcheck.given(cards_generator())
// ... assertions here
```

### Let Assert

`let assert` crashes if the pattern doesn't match. Use for cases that should be impossible:

```gleam
let assert Ok(tableau_subject) = tableau.start(db_pool)
let assert Ok(tableau_pid) = process.subject_owner(tableau_subject)
let assert Ok(_) = lustre.start(app, "#app", Nil)
```

### String Concatenation

Gleam has no string interpolation. Use `<>` for concatenation:

```gleam
"Hello, " <> name <> "!"
"Server started on http://localhost:" <> int.to_string(port)
```

For debug output, use `string.inspect`:

```gleam
io.println("Error: " <> string.inspect(error))
```

### Constants

```gleam
const port = 8000
const card_width = 140.0
```

### Imports

Gleam uses qualified imports with selective unqualified imports:

```gleam
import gleam/dict.{type Dict}
import gleam/option.{type Option, None, Some}
import gleam/erlang/process.{type Subject}
import card.{
  type CardMessage, type CardStatus, CardState, GetContent, Idle,
  ReceiveCard, ReportStatus, Shutdown, UpdatePosition,
}
```

---

## Gotchas & Pitfalls

### No if/else Statements

Gleam has no `if`/`else`. All conditionals use `case` expressions:

```gleam
// ❌ Does not exist in Gleam
if x > 0 { "positive" } else { "non-positive" }

// ✅ Use case with a guard
case x {
  x if x > 0 -> "positive"
  _ -> "non-positive"
}

// ✅ Use case on a Bool
case is_admin {
  True -> "welcome"
  False -> "denied"
}
```

### Module Naming (Erlang target)

Gleam module names must not collide with Erlang built-in modules. The compiler will error on names like `shell`, `io`, `file`, `lists`, `maps`, `string`, `binary`. Use a different name (e.g., `cmd` instead of `shell`).

### Int vs Float from JavaScript

JavaScript doesn't distinguish int/float. Always use `decode.one_of` to handle both:

```gleam
fn decode_number() -> decode.Decoder(Float) {
  decode.one_of(decode.float, [
    decode.int |> decode.map(int.to_float),
  ])
}
```

### WebSocket Process Ownership

Never access a WebSocket connection (`conn`) from a different process than the one that owns it. This will crash on the BEAM. Always use message passing.

### Always Return a Selector from websocket_init

If you want to receive `mist.Custom` messages in your WebSocket handler, you must return `option.Some(selector)` from the init function. Without it, custom messages are silently dropped.

### Process Links: Direction Matters

Always have the parent link to the child immediately after spawning. Never have the child link to the parent via a message (race condition).

### let assert is Not for User Input

Only use `let assert` for cases that should be logically impossible. For user input or external data, use proper `case` / `Result` handling.

### Squirrel Requires Running Database

The `gleam run -m squirrel` command connects to the database to verify queries. The database must be running with the schema applied.

---

## Common Dependencies

**Server (Erlang target):**
- `gleam_stdlib`, `gleam_erlang`, `gleam_otp` - Core
- `gleam_http`, `gleam_json` - HTTP and JSON
- `mist` - HTTP/WebSocket server
- `pog` - PostgreSQL client
- `youid` - UUID generation
- `simplifile` - File operations
- `tom` - TOML parsing
- `envoy` - Environment variables
- `cors_builder` - CORS middleware
- `squirrel` (dev) - SQL code generation

**Client (JavaScript target):**
- `gleam_stdlib`, `gleam_json` - Core
- `lustre` - Frontend framework (TEA)
- `lustre_http` - HTTP requests
- `lustre_dev_tools` (dev) - Client build tooling
- `qcheck` (dev) - Property-based testing
