# Paxos

This project features an implementation of the Paxos consensus algorithm. It features checks for agreement, validity, failure handling, leader failures, and concurrent ballots.

## Requirements

- Elixir and Erlang/OTP
- Linux, WSL, or another environment that supports the provided shell scripts

## Project files

- `paxos.ex` - paxos replica implementation
- `beb.ex` - best-effort broadcast layer
- `test/` - test scripts
- `seat_reserve.ex` - replicated seat reservation service
- `test/test_script_local.exs` / `test/test_script.exs` - local and distributed tests
- `example_script_local.exs` - seat reservation demo

## Running the tests & example

Run either test driver from the repository root:

```
elixir --sname coord test/test_script_local.exs
elixir --sname coord test/test_script.exs
```

On Linux/WSL, helper scripts are also available:

```sh
./test/run_test_local.sh
```

For distributed testing:

```sh
./test/run_test.sh
```

The test suite checks termination, agreement, validity, failure handling, and concurrent ballots.

After implementing the Paxos module, start the seat reservation demo:

```sh
./run_example_local.sh
```
