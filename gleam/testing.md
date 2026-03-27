# Testing in Gleam

## Setup

```toml
[dev-dependencies]
gleeunit = ">= 1.0.0 and < 2.0.0"
qcheck = ">= 1.0.2 and < 2.0.0"  # for property-based testing
```

## Basic Tests

Test functions must be `pub`, end with `_test`, and live in the `test/` directory:

```gleam
import gleeunit
import gleeunit/should

pub fn main() {
  gleeunit.main()
}

pub fn my_feature_test() {
  let result = my_module.do_thing()
  result |> should.equal(expected_value)
}

pub fn layout_empty_test() {
  let cards = dict.new()
  let result = layout.layout_cards(cards)
  dict.size(result) |> should.equal(0)
}
```

## Test Helpers

```gleam
fn make_card(id: String, x: Float, y: Float) -> Card {
  Card(
    id: id,
    parent_id: None,
    x: x,
    y: y,
    z_index: 0,
    content: "",
    status: Idle,
    expanded: False,
  )
}
```

## Property-Based Testing (qcheck)

```gleam
import qcheck

fn card_generator() -> qcheck.Generator(Card) {
  qcheck.map3(
    qcheck.non_empty_string(),
    qcheck.bounded_float(-1000.0, 1000.0),
    qcheck.bounded_float(-1000.0, 1000.0),
    fn(id, x, y) { make_card(id, x, y) },
  )
}

fn cards_generator() -> qcheck.Generator(List(Card)) {
  qcheck.generic_list(card_generator(), qcheck.bounded_int(0, 20))
}

/// Property: function preserves the set of keys
pub fn preserves_keys_test() {
  use cards <- qcheck.given(cards_generator())

  let input = cards |> list.map(fn(c) { #(c.id, c) }) |> dict.from_list
  let result = layout.layout_cards(input)

  let input_keys = dict.keys(input) |> set.from_list
  let result_keys = dict.keys(result) |> set.from_list

  input_keys |> should.equal(result_keys)
}
```
