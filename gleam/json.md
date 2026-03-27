# JSON Encoding & Decoding

Use the `gleam_json` package (version 3.x) for encoding, and `gleam/dynamic/decode` from stdlib for decoding.

- **Package**: `gleam_json` — `gleam add gleam_json`
- **Docs**: https://hexdocs.pm/gleam_json/
- **Decode docs**: https://hexdocs.pm/gleam_stdlib/gleam/dynamic/decode.html

## Encoding (Gleam -> JSON)

Build JSON values with `json.object`, `json.string`, `json.int`, `json.float`, `json.bool`, `json.null`, `json.array`:

```gleam
import gleam/json

// Object
let response =
  json.object([
    #("type", json.string("card_state")),
    #("id", json.string(id)),
    #("x", json.float(x)),
    #("y", json.float(y)),
    #("z_index", json.int(z_index)),
    #("active", json.bool(True)),
  ])
  |> json.to_string

// Optional values
#("parent_id", json.nullable(parent_id, of: json.string))

// Encoding a sum type
#("status", case status {
  Idle -> json.string("idle")
  Working(_) -> json.string("working")
  Error(e) -> json.object([#("error", json.string(e))])
})

// Arrays
json.array([1, 2, 3], of: json.int)
json.array(users, of: encode_user)

// Pre-built JSON values
json.preprocessed_array([json.int(1), json.float(2.0), json.string("3")])
```

### Nested Structures

```gleam
pub fn encode_config(config: Config) -> String {
  json.object([
    #("database", json.object([
      #("host", json.string(config.db_host)),
      #("port", json.int(config.db_port)),
    ])),
    #("features", json.array(config.features, of: json.string)),
  ])
  |> json.to_string
}
```

Use `json.to_string_tree()` instead of `json.to_string` when writing to IO — it's optimized for the BEAM VM.

## Decoding (JSON -> Gleam)

Use `gleam/dynamic/decode` (the v2 decode API). Decoders are built with `use` expressions:

```gleam
import gleam/dynamic/decode
import gleam/json

let decoder = {
  use name <- decode.field("name", decode.string)
  use age <- decode.field("age", decode.int)
  use email <- decode.optional_field("email", decode.string)
  decode.success(User(name: name, age: age, email: email))
}

case json.parse(json_string, decoder) {
  Ok(user) -> // use the user
  Error(_) -> // handle error
}
```

### Decoder as Reusable Function

```gleam
fn user_decoder() -> decode.Decoder(User) {
  use name <- decode.field("name", decode.string)
  use age <- decode.field("age", decode.int)
  decode.success(User(name: name, age: age))
}

pub fn decode_user(json_string: String) -> Result(User, json.DecodeError) {
  json.parse(from: json_string, using: user_decoder())
}
```

### Nested Field Access

```gleam
// decode.at for path-based access: { "user": { "profile": { "name": "Alice" } } }
let decoder = decode.at(["user", "profile", "name"], decode.string)

// decode.subfield for event properties
use class_name <- decode.subfield(["target", "className"], decode.string)
```

`decode.at()` paths must be homogeneous (all strings or all ints). For mixed access, chain multiple calls.

### Lists

```gleam
let users_decoder = decode.list(of: user_decoder)
json.parse(from: json_string, using: users_decoder)
```

### Then (Sequential Decoding)

```gleam
use status <- decode.then(decode.string)
case status {
  "idle" -> decode.success(Idle)
  "working" -> decode.success(Working(None))
  _ -> decode.failure(Idle, "valid status")
}
```

### One-of (Try Multiple Decoders)

```gleam
let flexible_status =
  decode.one_of(string_status_decoder, [
    {
      use error_msg <- decode.field("error", decode.string)
      decode.success(Error(error_msg))
    },
  ])
```

### Numbers from JavaScript

JavaScript doesn't distinguish int/float. Always handle both:

```gleam
fn decode_number() -> decode.Decoder(Float) {
  decode.one_of(decode.float, [
    decode.int |> decode.map(int.to_float),
  ])
}
```

### Dispatching on a Type Field

```gleam
let decoder = {
  use cmd_type <- decode.field("type", decode.string)
  case cmd_type {
    "request_status" -> decode.success(RequestStatus)
    "move_card" -> {
      use id <- decode.field("id", decode.string)
      use x <- decode.field("x", decode_number())
      use y <- decode.field("y", decode_number())
      decode.success(MoveCard(id, x, y))
    }
    _ -> decode.failure(RequestStatus, "Unknown command type")
  }
}
```

### Two-Pass Decoding

Determine type first, then decode body with a type-specific decoder:

```gleam
fn parse_server_message(message: String) -> Result(Msg, Nil) {
  let type_decoder = {
    use msg_type <- decode.field("type", decode.string)
    decode.success(msg_type)
  }

  case json.parse(message, type_decoder) {
    Ok("card_spawned") -> parse_card_spawned(message)
    Ok("card_state") -> parse_card_state(message)
    _ -> Error(Nil)
  }
}
```

### Custom Type Decoders (e.g., UUID from bit_array)

```gleam
fn uuid_decoder() {
  use bit_array <- decode.then(decode.bit_array)
  case uuid.from_bit_array(bit_array) {
    Ok(uuid) -> decode.success(uuid)
    Error(_) -> decode.failure(uuid.v7(), "Uuid")
  }
}
```

## Error Handling

Preserve structured errors — convert to strings only at the boundary:

```gleam
pub type AppError {
  JsonDecodeError(json.DecodeError)
}

pub fn parse_config(json_string: String) -> Result(Config, AppError) {
  json.parse(from: json_string, using: config_decoder)
  |> result.map_error(JsonDecodeError)
}

pub fn error_to_string(error: AppError) -> String {
  case error {
    JsonDecodeError(json.UnexpectedEndOfInput) ->
      "Unexpected end of JSON input"
    JsonDecodeError(json.UnexpectedByte(byte)) ->
      "Unexpected byte: " <> byte
    JsonDecodeError(json.UnexpectedSequence(seq)) ->
      "Unexpected sequence: " <> seq
    JsonDecodeError(json.UnableToDecode(errors)) ->
      "Unable to decode: " <> string.inspect(errors)
  }
}
```

## Anti-Patterns

### Never Construct JSON Strings Manually

```gleam
// ❌ Bad
"{\"name\":\"" <> name <> "\",\"age\":" <> int.to_string(age) <> "}"

// ✅ Good
json.object([#("name", json.string(name)), #("age", json.int(age))])
|> json.to_string
```

### Never Parse JSON with String Manipulation

```gleam
// ❌ Bad
case string.split(json, "\"data\":[\"") { ... }

// ✅ Good
let decoder = decode.at(["data"], decode.at([0], decode.string))
json.parse(from: json, using: decoder)
```

### Never Stringify Errors Immediately

```gleam
// ❌ Bad
json.parse(from: body, using: decoder)
|> result.map_error(fn(err) { "Parse error: " <> string.inspect(err) })

// ✅ Good
json.parse(from: body, using: decoder)
|> result.map_error(JsonError)
```
