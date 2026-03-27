# TOML Configuration

Use the `tom` library for parsing TOML configuration files in Gleam.

- **Package**: `tom` (version 1.x) — `gleam add tom`
- **Docs**: https://hexdocs.pm/tom/
- **TOML spec**: https://toml.io/

## Parsing

```gleam
import tom

pub fn load_config(content: String) -> Result(tom.Toml, tom.ParseError) {
  tom.parse(content)
}
```

## Accessing Values

Use path-based getters for direct navigation:

```gleam
tom.get_string(toml, ["database", "host"])   // -> Result(String, GetError)
tom.get_int(toml, ["server", "port"])        // -> Result(Int, GetError)
tom.get_float(toml, ["threshold"])           // -> Result(Float, GetError)
tom.get_bool(toml, ["features", "enabled"])  // -> Result(Bool, GetError)
tom.get_array(toml, ["items"])               // -> Result(List(tom.Value), GetError)
tom.get_table(toml, ["section"])             // -> Result(tom.Toml, GetError)
tom.get_date(toml, ["start_date"])           // -> Result(Date, GetError)
tom.get_time_of_day(toml, ["alarm"])         // -> Result(TimeOfDay, GetError)
tom.get_timestamp(toml, ["created_at"])      // -> Result(Timestamp, GetError)
```

### Extract Section First

When accessing multiple fields from the same section, get the table once:

```gleam
// ✅ Good: get section once, then access relative paths
use db <- result.try(
  tom.get_table(toml, ["database"])
  |> result.map_error(fn(err) { TomlGetError("database", err) })
)
use host <- result.try(tom.get_string(db, ["host"]))
use port <- result.try(tom.get_int(db, ["port"]))

// ❌ Bad: traversing from root every time
use host <- result.try(tom.get_string(toml, ["database", "host"]))
use port <- result.try(tom.get_int(toml, ["database", "port"]))
```

**Pitfall:** After extracting a section with `get_table`, use relative paths — don't repeat the section prefix:

```gleam
use db <- result.try(tom.get_table(toml, ["database"]))
use host <- result.try(tom.get_string(db, ["host"]))       // ✅ relative
// NOT: tom.get_string(db, ["database", "host"])            // ❌ wrong!
```

## Error Handling

Tom has two distinct error types — preserve them:

```gleam
pub type ConfigError {
  FileReadError(path: String)
  TomlParseError(tom.ParseError)
  TomlGetError(field: String, tom.GetError)
}

// tom.ParseError variants:
//   Unexpected(got: String, expected: String)
//   KeyAlreadyInUse(key: List(String))

// tom.GetError variants:
//   NotFound(key: List(String))
//   WrongType(key: List(String), expected: String, got: String)
```

## Complete Config Loading Pattern

```gleam
import gleam/result
import simplifile
import tom

pub type AppConfig {
  AppConfig(server: ServerConfig, database: DatabaseConfig)
}

pub fn load_config(path: String) -> Result(AppConfig, ConfigError) {
  use content <- result.try(
    simplifile.read(path)
    |> result.map_error(fn(_) { FileReadError(path) })
  )

  use toml <- result.try(
    tom.parse(content)
    |> result.map_error(TomlParseError)
  )

  use server <- result.try(load_server_config(toml))
  use database <- result.try(load_database_config(toml))

  Ok(AppConfig(server: server, database: database))
}

fn load_server_config(toml: tom.Toml) -> Result(ServerConfig, ConfigError) {
  use section <- result.try(
    tom.get_table(toml, ["server"])
    |> result.map_error(fn(err) { TomlGetError("server", err) })
  )

  use host <- result.try(
    tom.get_string(section, ["host"])
    |> result.map_error(fn(err) { TomlGetError("server.host", err) })
  )

  use port <- result.try(
    tom.get_int(section, ["port"])
    |> result.map_error(fn(err) { TomlGetError("server.port", err) })
  )

  Ok(ServerConfig(host: host, port: port))
}
```

## Working with Arrays

```gleam
pub fn get_allowed_hosts(toml: tom.Toml) -> Result(List(String), ConfigError) {
  use array <- result.try(
    tom.get_array(toml, ["server", "allowed_hosts"])
    |> result.map_error(fn(err) { TomlGetError("server.allowed_hosts", err) })
  )

  array
  |> list.try_map(fn(value) {
    tom.as_string(value)
    |> result.map_error(fn(err) { TomlGetError("allowed_hosts[]", err) })
  })
}
```

## Working with Tables

```gleam
pub fn get_plugins(toml: tom.Toml) -> Result(Dict(String, PluginConfig), ConfigError) {
  use plugins_table <- result.try(
    tom.get_table(toml, ["plugins"])
    |> result.map_error(fn(err) { TomlGetError("plugins", err) })
  )

  plugins_table
  |> dict.to_list()
  |> list.try_map(fn(entry) {
    let #(name, value) = entry
    use plugin_table <- result.try(
      tom.as_table(value)
      |> result.map_error(fn(err) { TomlGetError("plugins." <> name, err) })
    )

    use enabled <- result.try(
      tom.get_bool(plugin_table, ["enabled"])
      |> result.map_error(fn(err) { TomlGetError("plugins." <> name <> ".enabled", err) })
    )

    Ok(#(name, PluginConfig(enabled: enabled)))
  })
  |> result.map(dict.from_list)
}
```

## Optional Fields with Defaults

```gleam
let port = tom.get_int(toml, ["server", "port"]) |> result.unwrap(8080)
```

## Environment Variable Overrides

```gleam
import envoy

pub fn load_config_with_overrides(path: String) -> Result(Config, ConfigError) {
  let file_config = load_config_from_file(path) |> option.from_result

  use host <- result.try(get_config_value(
    env_var: "APP_HOST",
    file_value: option.map(file_config, fn(c) { c.host }),
    field_name: "host",
  ))

  use port_str <- result.try(get_config_value(
    env_var: "APP_PORT",
    file_value: option.map(file_config, fn(c) { int.to_string(c.port) }),
    field_name: "port",
  ))

  Ok(Config(host: host, port: result.unwrap(int.parse(port_str), 8080)))
}

fn get_config_value(
  env_var env_var: String,
  file_value file_value: Option(String),
  field_name field_name: String,
) -> Result(String, ConfigError) {
  case envoy.get(env_var) {
    Ok(value) -> Ok(value)
    Error(_) -> case file_value {
      Some(value) -> Ok(value)
      None -> Error(MissingField(field: field_name, env_var: env_var))
    }
  }
}
```

## Validation After Parsing

```gleam
pub fn load_and_validate(path: String) -> Result(Config, ConfigError) {
  use config <- result.try(load_config(path))

  case config.server.port >= 1 && config.server.port <= 65535 {
    True -> Ok(config)
    False -> Error(ValidationError("Port must be between 1 and 65535"))
  }
}
```
