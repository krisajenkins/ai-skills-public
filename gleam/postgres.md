# PostgreSQL with pog & squirrel

## Stack

- **pog** - PostgreSQL client for Gleam (connection pooling, query execution)
- **squirrel** - Code generation from SQL files (type-safe queries)
- **dbmate** - Database migrations

## Connection Setup

```gleam
import pog

// Create a named pool
let db_pool = process.new_name("db_pool")

let assert Ok(_) =
  pog.default_config(db_pool)
  |> pog.host("localhost")
  |> pog.port(5432)
  |> pog.user("postgres")
  |> pog.password(option.Some("password"))
  |> pog.database("mydb")
  |> pog.pool_size(10)
  |> pog.start

// Get a connection from the named pool
let db = pog.named_connection(db_pool)
```

## Squirrel Workflow

1. Write SQL in `src/sql/my_query.sql`
2. Run `gleam run -m squirrel` (requires running PostgreSQL)
3. Squirrel generates type-safe Gleam functions in `src/sql.gleam`

**SQL file example (`src/sql/get_all_note_cards.sql`):**
```sql
SELECT c.id::text, c.x::float8, c.y::float8, c.z_index, n.markdown
FROM cards c
JOIN note_cards n ON n.card_id = c.id
WHERE c.card_type = 'note'
ORDER BY c.created_at ASC
```

**Insert with CTE (`src/sql/insert_note_card.sql`):**
```sql
WITH new_card AS (
  INSERT INTO cards (id, card_type, x, y, z_index)
  VALUES ($1, 'note', $2, $3, $4)
  RETURNING id
)
INSERT INTO note_cards (card_id, markdown)
SELECT id, $5 FROM new_card
```

**Generated code (auto-generated, do not edit):**
```gleam
pub fn get_all_note_cards(
  db: pog.Connection,
) -> Result(pog.Returned(GetAllNoteCardsRow), pog.QueryError) {
  // ...
}

pub fn insert_note_card(
  db: pog.Connection,
  arg_1: Uuid,
  arg_2: Float,
  arg_3: Float,
  arg_4: Int,
  arg_5: String,
) -> Result(pog.Returned(Nil), pog.QueryError) {
  // ...
}
```

**Using generated queries:**
```gleam
case sql.get_all_note_cards(db) {
  Ok(result) -> {
    list.each(result.rows, fn(row) {
      // row.id, row.x, row.y, row.z_index, row.markdown
      // are all properly typed
    })
  }
  Error(e) -> io.println("Failed: " <> pog_error_to_string(e))
}
```

## Database Migrations (dbmate)

```bash
# Create a new migration
dbmate new create_something_table

# Run migrations
dbmate up
```

**Table inheritance pattern** for type-specific data:

```sql
-- Base table with common fields
CREATE TABLE cards (
  id uuid PRIMARY KEY,
  card_type text NOT NULL,
  x double precision NOT NULL,
  y double precision NOT NULL,
  z_index integer DEFAULT 0 NOT NULL,
  created_at timestamptz DEFAULT now() NOT NULL
);

-- Type-specific table with FK CASCADE delete
CREATE TABLE note_cards (
  card_id uuid PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
  markdown text NOT NULL
);
```

## Error Handling

```gleam
fn pog_error_to_string(error: pog.QueryError) -> String {
  case error {
    pog.ConstraintViolated(message, constraint, detail) ->
      "Constraint violated: " <> message <> " (" <> constraint <> ") " <> detail
    pog.PostgresqlError(code, name, message) ->
      "PostgreSQL error: " <> code <> " " <> name <> " - " <> message
    pog.UnexpectedArgumentCount(expected, got) ->
      "Unexpected argument count: expected "
      <> int.to_string(expected) <> ", got " <> int.to_string(got)
    pog.UnexpectedArgumentType(expected, got) ->
      "Unexpected argument type: expected " <> expected <> ", got " <> got
    pog.UnexpectedResultType(errors) ->
      "Unexpected result type: "
      <> int.to_string(list.length(errors)) <> " decode errors"
    pog.QueryTimeout -> "Query timeout"
    pog.ConnectionUnavailable -> "Connection unavailable"
  }
}
```
