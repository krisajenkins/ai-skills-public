# FFI (Foreign Function Interface)

## JavaScript FFI (for `target = "javascript"`)

**Gleam bindings file (`websocket.gleam`):**
```gleam
pub type WebSocket

pub type WebSocketEvent

@external(javascript, "./websocket_ffi.mjs", "connectWebSocket")
fn do_connect_websocket(url: String) -> WebSocket

@external(javascript, "./websocket_ffi.mjs", "onWebSocketOpen")
fn on_websocket_open(ws: WebSocket, callback: fn(WebSocketEvent) -> Nil) -> Nil

@external(javascript, "./websocket_ffi.mjs", "sendWebSocketMessage")
fn do_send_websocket_message(ws: WebSocket, message: String) -> Nil
```

**JavaScript implementation (`websocket_ffi.mjs`):**
```javascript
export function connectWebSocket(url) {
  return new WebSocket(url);
}

export function onWebSocketOpen(ws, callback) {
  ws.addEventListener("open", (event) => {
    callback(event);
  });
}

export function sendWebSocketMessage(ws, message) {
  ws.send(message);
}
```

Key points:
- FFI file path is relative to the Gleam file
- Use `.mjs` extension for ES modules
- Opaque types (`pub type WebSocket`) represent JavaScript objects that Gleam doesn't inspect

## Erlang FFI (for `target = "erlang"`)

**Gleam bindings (`cmd.gleam`):**
```gleam
@external(erlang, "cmd_ffi", "run")
fn run(
  executable: String,
  args: List(String),
  dir: String,
  stdin: String,
) -> Result(#(Int, String), String)
```

**Erlang implementation (`cmd_ffi.erl`):**
```erlang
-module(cmd_ffi).
-export([run/4]).

run(Executable, Args, Dir, Stdin) ->
    case os:find_executable(binary_to_list(Executable)) of
        false -> {error, <<"command not found: ", Executable/binary>>};
        Path ->
            Port = open_port({spawn_executable, Path}, [
                {args, [binary_to_list(A) || A <- Args]},
                {cd, binary_to_list(Dir)},
                stream, binary, exit_status, stderr_to_stdout
            ]),
            collect(Port, [])
    end.

collect(Port, Acc) ->
    receive
        {Port, {data, Data}} -> collect(Port, [Data | Acc]);
        {Port, {exit_status, Code}} ->
            Output = list_to_binary(lists:reverse(Acc)),
            {ok, {Code, Output}}
    after 30000 ->
        port_close(Port),
        {error, <<"timeout">>}
    end.
```

Key points:
- The Erlang module name must match the first argument to `@external`
- Gleam `String` maps to Erlang binary (`<<"hello">>`)
- Gleam `List` maps to Erlang list
- Gleam `Result(Ok, Err)` maps to Erlang `{ok, Value}` / `{error, Reason}`
- Gleam tuples `#(a, b)` map to Erlang tuples `{A, B}`
- Place `.erl` files in `src/` alongside `.gleam` files

## Wrapping FFI Cleanly

Keep FFI functions private, expose clean Gleam API:

```gleam
@external(erlang, "cmd_ffi", "run")
fn run(executable: String, args: List(String), dir: String, stdin: String)
  -> Result(#(Int, String), String)

pub type CommandResult {
  CommandResult(exit_code: Int, output: String)
}

pub fn command(executable: String, args: List(String), dir: String, stdin: String)
  -> Result(CommandResult, String) {
  case run(executable, args, dir, stdin) {
    Ok(#(code, output)) -> Ok(CommandResult(code, output))
    Error(e) -> Error(e)
  }
}

pub fn exec(executable: String, args: List(String), dir: String)
  -> Result(CommandResult, String) {
  command(executable, args, dir, "")
}
```
