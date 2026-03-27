# Lustre Frontend Framework

Lustre implements The Elm Architecture (TEA): Model, Msg, init, update, view.

- **Package**: `lustre` (v5.4+), install with `gleam add lustre`
- **Dev tools**: `gleam add lustre_dev_tools --dev`
- **Docs**: https://hexdocs.pm/lustre

## Application Types

```gleam
// Full app with side effects (most common)
let app = lustre.application(init, update, view)
let assert Ok(_) = lustre.start(app, "#app", Nil)

// Simple app without effects (update returns just Model)
let app = lustre.simple(init, update, view)

// Server component
let assert Ok(_) = lustre.start_server_component(app, Nil)

// Register as Web Component / Custom Element
let assert Ok(_) = lustre.register(app, "my-component")
```

## Application Setup

```gleam
import lustre
import lustre/effect.{type Effect}

pub fn main() {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
}

fn init(_flags) -> #(Model, Effect(Msg)) {
  let model = Model(
    websocket: None,
    connection_status: Disconnected,
    cards: dict.new(),
  )
  #(model, websocket.connect("ws://localhost:8000/ws"))
}
```

## Message Naming Convention

Use Subject-Verb-Object naming to make the update function self-documenting:

```gleam
pub type Msg {
  // User actions
  UserClickedNewNote
  UserClickedLayout
  UserTypedNoteContent(content: String)
  UserBlurredNoteEditor(card_id: String)
  UserClickedNoteBody(card_id: String, current_content: String)
  UserClickedTableau

  // Server/WebSocket events
  WebSocketConnected(WebSocket)
  ServerSentMessage(String)
  WebSocketDisconnected
  WebSocketErrorOccurred

  // Parsed server events
  CardSpawned(id: String, parent_id: Option(String), x: Float, y: Float)
  CardStateUpdated(Card)
  CardRemoved(id: String)

  // UI interactions
  StartDrag(card_id: String, mouse_x: Float, mouse_y: Float)
  Drag(mouse_x: Float, mouse_y: Float)
  StopDrag
  DeleteCard(card_id: String)
  ToggleExpand(card_id: String)
}
```

## Update Function

Returns `#(Model, Effect(Msg))`. Use `effect.none()` when no side effects are needed:

```gleam
fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    WebSocketConnected(ws) -> {
      #(
        Model(..model, websocket: Some(ws), connection_status: Connected),
        websocket.send(ws, "{\"type\":\"request_status\"}"),
      )
    }

    UserClickedNewNote -> {
      case model.websocket {
        Some(ws) -> {
          let msg = json.object([...]) |> json.to_string
          #(model, websocket.send(ws, msg))
        }
        None -> #(model, effect.none())
      }
    }

    ToggleExpand(card_id) -> {
      case dict.get(model.cards, card_id) {
        Ok(card) -> {
          let updated = Card(..card, expanded: !card.expanded)
          let new_cards = dict.insert(model.cards, card_id, updated)
          #(Model(..model, cards: new_cards), effect.none())
        }
        Error(_) -> #(model, effect.none())
      }
    }
  }
}
```

## Recursive Update (re-dispatching parsed messages)

```gleam
ServerSentMessage(message) -> {
  case parse_server_message(message) {
    Ok(card_msg) -> update(model, card_msg)  // Re-enter update
    Error(_) -> #(model, effect.none())
  }
}
```

## Effects

All side effects go through `effect.from()`:

```gleam
pub fn connect(url: String) -> Effect(Msg) {
  effect.from(fn(dispatch) {
    let ws = do_connect_websocket(url)
    on_websocket_open(ws, fn(_event) { dispatch(WebSocketConnected(ws)) })
    on_websocket_message(ws, fn(event) {
      let message = get_message_data(event)
      dispatch(ServerSentMessage(message))
    })
  })
}

pub fn send(ws: WebSocket, message: String) -> Effect(Msg) {
  effect.from(fn(_dispatch) {
    do_send_websocket_message(ws, message)
    Nil
  })
}
```

Batch multiple effects:

```gleam
#(model, effect.batch(move_effects))
```

## View Layer

```gleam
import lustre/attribute.{class, style}
import lustre/element.{type Element, text}
import lustre/element/html.{div, h1, p}
import lustre/element/keyed
import lustre/event

pub fn view(model: Model) -> Element(Msg) {
  div([class("app-container")], [
    view_header(model),
    view_content(model),
  ])
}
```

**Single style property** with `attribute.style`:
```gleam
div([
  style("position", "absolute"),
  style("left", float.to_string(card.x) <> "px"),
  style("top", float.to_string(card.y) <> "px"),
  style("z-index", int.to_string(card.z_index)),
], children)
```

**Multiple style properties** with `attribute.styles`:
```gleam
import lustre/attribute.{styles}

let container_styles = [
  #("max-width", "30ch"),
  #("margin", "0 auto"),
  #("display", "flex"),
  #("gap", "1em"),
]
html.div([styles(container_styles)], children)
```

Extract reusable style helpers as functions returning `List(#(String, String))`, compose with `list.append`.

**Conditional classes:**
```gleam
let expanded_class = case card.expanded {
  True -> " card-expanded"
  False -> ""
}
class("card " <> status_class <> expanded_class)
```

**Events:**
```gleam
// Simple click
event.on_click(UserClickedNewNote)

// Input
event.on_input(UserTypedNoteContent)

// Custom event with decoder
event.on("mousemove", decode_mouse_move())
event.on("mouseup", decode.success(StopDrag))
event.on("blur", decode.success(UserBlurredNoteEditor(card.id)))

// Prevent parent event handlers
event.on("mousedown", decode.success(StopDrag))  // stops drag on buttons
```

**Event decoders (reading event properties):**
```gleam
fn decode_mouse_move() -> decode.Decoder(Msg) {
  use x <- decode.field("clientX", decode_number())
  use y <- decode.field("clientY", decode_number())
  decode.success(Drag(x, y))
}

// Nested event properties
fn decode_tableau_click() -> decode.Decoder(Msg) {
  use class_name <- decode.subfield(["target", "className"], decode.string)
  case string.contains(class_name, "tableau") {
    True -> decode.success(UserClickedTableau)
    False -> decode.failure(UserClickedTableau, "Not tableau")
  }
}
```

## Keyed Elements

Use `lustre/element/keyed` (not `element.keyed`) for dynamic lists:

```gleam
import lustre/element/keyed

keyed.div(
  [class("cards-container")],
  list.map(cards, fn(pair) {
    let #(id, card) = pair
    #(id, view_card(card))
  }),
)
```

## Disabled State Pattern

Derive UI state from model at top of view function:

```gleam
let is_disconnected = model.connection_status != Connected
button([disabled(is_disconnected), on_click(Send)], [text("Send")])
```

## Debouncing (Lustre 5.4+)

```gleam
event.on_input(UserTypedSearch) |> event.debounce(300)
```

## Properties vs Attributes

For dynamic DOM properties (like textarea value), use `attribute.property`:

```gleam
attribute.property("value", json.string(model.edit_content))
```

## Components vs View Functions

**Prefer plain view functions by default.** Only use components when you need encapsulated internal state, cross-project reusability, Web Component export, or server components.

```gleam
// View function (preferred) — no internal state, just parameters
fn view_card(title: String, content: String, on_click: Msg) -> Element(Msg) {
  div([class("card"), event.on_click(on_click)], [
    h2([], [text(title)]),
    p([], [text(content)]),
  ])
}
```

Don't use components for code organization, styling, or simple reusable UI — modules and view functions handle those.

## Routing with Modem

```gleam
import modem

type Route {
  Home
  About
  User(id: String)
  NotFound
}

fn init(flags) -> #(Model, Effect(Msg)) {
  #(Model(route: Home, ..), modem.init(on_route_change))
}

fn on_route_change(uri: Uri) -> Msg {
  RouteChanged(parse_route(uri))
}

fn parse_route(uri: Uri) -> Route {
  case uri.path_segments(uri.path) {
    [] -> Home
    ["about"] -> About
    ["user", id] -> User(id)
    _ -> NotFound
  }
}
```

## Common Patterns

**RemoteData for loading states:**
```gleam
type RemoteData(data, error) {
  NotAsked
  Loading
  Success(data)
  Failure(error)
}

fn view(model: Model) -> Element(Msg) {
  case model.data {
    NotAsked -> div([], [text("Click to load")])
    Loading -> div([], [text("Loading...")])
    Success(items) -> view_items(items)
    Failure(err) -> div([class("error")], [text(err)])
  }
}
```

**Form handling:**
```gleam
UserTypedEmail(email) -> #(
  Model(..model, form: FormData(..model.form, email: email)),
  effect.none(),
)
UserSubmittedForm -> case validate_form(model.form) {
  Ok(_) -> #(Model(..model, submitting: True), submit_form(model.form))
  Error(validation) -> #(Model(..model, validation: validation), effect.none())
}
```

**Conditional rendering:**
```gleam
case model.show_banner {
  True -> view_banner()
  False -> element.none()
}
```

## Testing Views

```gleam
import lustre/dev/query

pub fn view_renders_count_test() {
  let element = view(Model(count: 42))
  element
  |> query.find(".count")
  |> query.text()
  |> should.equal("42")
}
```

## SSR & Deployment

```gleam
// Server-side rendering
view(model) |> element.to_string()
```

**Dev server:** `gleam run -m lustre/dev start`
**Production build:** `gleam run -m lustre/dev build` — deploy the `dist/` directory to any static host.
TailwindCSS v4 is auto-detected by the dev tools.

## Project Structure

```
my_app/
├── src/
│   ├── my_app.gleam            # Entry point (main, update)
│   ├── my_app/
│   │   ├── model.gleam         # Model types + init
│   │   ├── msg.gleam           # Message types
│   │   ├── view.gleam          # Top-level view
│   │   ├── view/               # Sub-views
│   │   └── api.gleam           # API effects
│   └── ffi.mjs                 # JavaScript FFI
├── assets/                     # Static assets (served at /assets/)
├── gleam.toml
└── manifest.toml
```

## Common Mistakes

- Don't perform side effects directly in update — use `effect.from`
- Don't store functions in the model — models should be data only
- Don't nest effects — use `effect.batch()`
- Don't use components prematurely — start with view functions
- Don't store derived data in the model — compute in the view
