# Paxos

An Elixir implementation of the Paxos consensus protocol, developed for a distributed systems class. The project also includes a replicated seat reservation example.

## Requirements

- Elixir and Erlang/OTP
- Linux, WSL, or another environment that supports the provided shell scripts

## Project files

- `paxos.ex` - Paxos replica implementation
- `beb.ex` - best-effort broadcast layer
- `paxos_test.ex` - Paxos test cases
- `test_harness.ex` - test coordination and process setup
- `seat_reserve.ex` - replicated seat reservation service
- `test_script_local.exs` / `test_script.exs` - local and distributed test drivers
- `example_script_local.exs` - seat reservation demo

## Running the tests

Clean up any existing Erlang nodes and run the local test suite:

```sh
./run_test_local.sh
```

For distributed testing:

```sh
./run_test.sh
```

The test suite checks termination, agreement, validity, failure handling, and concurrent ballots.

## Running the example

After implementing the Paxos module, start the seat reservation demo:

```sh
./run_example_local.sh
```

The demo starts three replicated seat reservation services. Use `SeatReserve.reserve/4` and `SeatReserve.get_status/3` to interact with them.