# Processes, Subjects & OTP Actors

## Processes & Subjects

Gleam on the BEAM uses lightweight processes with typed message passing via Subjects.

### Core Types

- `Subject(msg)` - A typed channel for sending messages to a process
- `Selector(msg)` - Selects messages from multiple subjects
- `process.Name(msg)` - A named process reference (for shared resources like DB pools)

### Creating and Sending

```gleam
import gleam/erlang/process

let self = process.new_subject()

process.send(tableau_subject, RegisterClient(client_id, self))

let selector =
  process.new_selector()
  |> process.select(for: self)
```

### Process Linking

**Parent links to child, not the other way around.** Link immediately after spawning to prevent race conditions:

```gleam
let assert Ok(tableau_subject) = tableau.start()
let assert Ok(tableau_pid) = process.subject_owner(tableau_subject)
process.link(tableau_pid)
```

### Named Processes

For shared resources like database pools:

```gleam
let db_pool = process.new_name("db_pool")

pog.default_config(db_pool)
|> pog.host("localhost")
|> pog.start

let db = pog.named_connection(db_pool)
```

### Keep Alive

For server main functions:

```gleam
process.sleep_forever()
```

---

## OTP Actors

Use `gleam_otp` for the actor system. Actors are processes with managed state and message handling.

### Basic Actor Pattern

```gleam
import gleam/otp/actor
import gleam/erlang/process.{type Subject}

pub type MyState {
  MyState(count: Int, name: String)
}

pub type MyMessage {
  Increment
  GetCount(reply_to: Subject(Int))
  Shutdown
}

pub fn start() -> Result(Subject(MyMessage), actor.StartError) {
  actor.new(MyState(count: 0, name: "counter"))
  |> actor.on_message(handle_message)
  |> actor.start
  |> result.map(fn(started) { started.data })
}

fn handle_message(
  state: MyState,
  message: MyMessage,
) -> actor.Next(MyState, MyMessage) {
  case message {
    Increment ->
      actor.continue(MyState(..state, count: state.count + 1))

    GetCount(reply_to) -> {
      process.send(reply_to, state.count)
      actor.continue(state)
    }

    Shutdown -> actor.stop()
  }
}
```

### Actor with Self-Reference (Initialiser)

When an actor needs its own Subject (e.g., to pass to child actors or set up timers):

```gleam
pub fn start(
  db_pool: process.Name(pog.Message),
) -> Result(Subject(TableauMessage), actor.StartError) {
  actor.new_with_initialiser(1000, fn(self) {
    let state =
      TableauState(
        self: self,
        clients: dict.new(),
        cards: dict.new(),
        db_pool: db_pool,
      )
    Ok(actor.initialised(state) |> actor.returning(self))
  })
  |> actor.on_message(handle_message)
  |> actor.start
  |> result.map(fn(started) { started.data })
}
```

### Actor with Custom Selector

For actors that receive messages from multiple sources:

```gleam
pub fn start(config: Config) -> Result(Subject(Message), actor.StartError) {
  actor.new_with_initialiser(1000, fn(subject) {
    let state = State(subject: subject, config: config)

    let selector =
      process.new_selector()
      |> process.select(subject)
      |> process.select_map(other_subject, fn(msg) { Wrapped(msg) })

    actor.initialised(state)
    |> actor.selecting(selector)
    |> actor.returning(subject)
    |> Ok
  })
  |> actor.on_message(handle_message)
  |> actor.start
  |> result.map(fn(started) { started.data })
}
```

### Actor Registration Pattern

Actors that register themselves with a parent on startup:

```gleam
pub fn start(
  id: CardId,
  content: String,
  x: Float,
  y: Float,
  tableau: Subject(TableauMessage),
) -> Result(Subject(CardMessage), actor.StartError) {
  actor.new(NoteState(id: id, content: content, x: x, y: y))
  |> actor.on_message(handle_message)
  |> actor.start
  |> result.map(fn(started) {
    let subject = started.data
    process.send(tableau, RegisterCard(id, subject))
    process.send(tableau, Broadcast(CardSpawned(id, None, x, y)))
    subject
  })
}
```

### Call Pattern (Request/Reply)

```gleam
pub type Message {
  GetValue(reply_with: Subject(String))
}

fn handle_message(state: State, message: Message) -> actor.Next(State, Message) {
  case message {
    GetValue(client) -> {
      process.send(client, state.value)
      actor.continue(state)
    }
  }
}

// From the caller:
let value = process.call(actor_subject, 100, GetValue)
```

### Periodic Actions with Timers

Use `process.send_after()` for recurring work:

```gleam
pub type Message {
  Tick
  Start
}

fn handle_message(state: State, message: Message) -> actor.Next(State, Message) {
  case message {
    Start -> {
      process.send_after(state.self, 10_000, Tick)
      actor.continue(state)
    }

    Tick -> {
      do_work(state)
      process.send_after(state.self, 10_000, Tick)
      actor.continue(state)
    }
  }
}
```

### Central Coordinator Pattern

A coordinator actor that tracks clients and cards, routes messages between them:

```gleam
fn handle_message(state, message) {
  case message {
    RegisterClient(id, subject) -> {
      let new_clients = dict.insert(state.clients, id, subject)
      actor.continue(TableauState(..state, clients: new_clients))
    }

    UnregisterClient(id) -> {
      let new_clients = dict.delete(state.clients, id)
      actor.continue(TableauState(..state, clients: new_clients))
    }

    Broadcast(msg) -> {
      dict.each(state.clients, fn(_id, subject) {
        process.send(subject, msg)
      })
      actor.continue(state)
    }

    ClientRequest(_client_id, request) ->
      handle_client_request(state, request)
  }
}
```

### Breaking Import Cycles

When actors need to communicate with each other, put shared message types in a separate module:

```gleam
// tableau_types.gleam - shared types
pub type TableauMessage {
  RegisterCard(card_id: CardId, subject: Subject(CardMessage))
  Broadcast(msg: BroadcastMessage)
  ClientRequest(client_id: ClientId, request: ClientCommand)
}

// tableau.gleam - imports tableau_types
// note_card.gleam - also imports tableau_types (not tableau)
```

---

## Supervisors

Use `gleam/otp/static_supervisor` for managing child actors with automatic restart.

### Basic Supervisor

```gleam
import gleam/otp/actor
import gleam/otp/static_supervisor.{type Supervisor} as supervisor

pub fn start(config: Config) -> Result(actor.Started(Supervisor), actor.StartError) {
  supervisor.new(supervisor.OneForOne)
  |> supervisor.add(clock_actor.supervised(config))
  |> supervisor.add(warehouse_actor.supervised(config))
  |> supervisor.start
}
```

### Supervision Strategies

- **OneForOne** (most common) — If one child crashes, only that child is restarted
- **OneForAll** — If one child crashes, all children are terminated and restarted
- **RestForOne** — If one child crashes, that child and all children started after it are restarted

### Making Actors Supervisable

Actors need a `start()` that returns the full `Started` type, and a `supervised()` that wraps it:

```gleam
import gleam/otp/actor
import gleam/otp/supervision.{type ChildSpecification}

pub fn start(config: Config) -> Result(actor.Started(Subject(Message)), actor.StartError) {
  actor.new_with_initialiser(1000, fn(subject) {
    let state = State(config: config, self: subject)
    actor.initialised(state) |> actor.returning(subject) |> Ok
  })
  |> actor.on_message(handle_message)
  |> actor.start
}

pub fn supervised(config: Config) -> ChildSpecification(Subject(Message)) {
  supervision.worker(fn() { start(config) })
}
```

**Important:** `start()` for supervised actors must return `Result(actor.Started(Subject(Message)), actor.StartError)` — not just the Subject. Don't extract `.data` here.

### Child Specification Options

```gleam
import gleam/otp/supervision

// Permanent (default) — always restart
supervision.worker(fn() { start(config) })

// Transient — restart only on abnormal exit
supervision.worker(fn() { start(config) })
|> supervision.restart(supervision.Transient)

// Temporary — never restart
supervision.worker(fn() { start(config) })
|> supervision.restart(supervision.Temporary)

// Custom shutdown timeout
supervision.worker(fn() { start(config) })
|> supervision.timeout(ms: 10_000)
```

---

## Common Mistakes

1. **Don't use `actor.InitResult`, `actor.Ready`, or `actor.start_spec()`** — these don't exist in gleam_otp 1.2.0+. Use `actor.new()`, `actor.new_with_initialiser()`, and `actor.initialised()`.

2. **Don't use `actor.Continue` / `actor.Stop` constructors** — use the functions `actor.continue()`, `actor.stop()`, `actor.stop_abnormal()`.

3. **Don't use `process.selecting()`** — it doesn't exist. Use `process.select()` or `process.select_map()`.

4. **Message handler signature** — Always `fn(State, Message) -> actor.Next(State, Message)`. Not `fn(Message, State)`, and not `actor.Next(Message, State)`.

5. **Extracting the Subject** — After starting a non-supervised actor:
   ```gleam
   // ✅ Correct
   actor.start(builder)
   |> result.map(fn(started) { started.data })
   
   // ❌ Wrong — can't destructure Started directly
   let assert Ok(subject) = actor.start(builder)
   ```

6. **Supervised actors must return `Started`** — Don't call `.data` in the `start()` function if the actor will be supervised:
   ```gleam
   // ❌ Wrong for supervised actors
   pub fn start() -> Result(Subject(Message), actor.StartError) {
     actor.start(builder) |> result.map(fn(s) { s.data })
   }
   
   // ✅ Correct for supervised actors
   pub fn start() -> Result(actor.Started(Subject(Message)), actor.StartError) {
     actor.start(builder)
   }
   ```

---

## Testing Actors

```gleam
import gleeunit/should

pub fn actor_test() {
  let assert Ok(actor) = start()

  let client = process.new_subject()

  process.send(actor, RegisterClient("test", client))
  process.send(actor, Broadcast("hello"))

  let selector = process.new_selector() |> process.select(client)
  let assert Ok(message) = process.selector_receive(selector, 100)

  message |> should.equal("hello")
}
```

## Dependencies

- `gleam_otp` — Core OTP abstractions (actors, supervisors)
- `gleam_erlang` — Erlang interop (processes, atoms, etc.)
- `mist` — HTTP/WebSocket server (has its own actor-like patterns, see [mist.md](mist.md))
