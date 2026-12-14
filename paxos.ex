defmodule Paxos do
  @max_retries 10
  @retry_delay 50
  @collect_timeout 500

  # name: unique atom for this Paxos process, e.g. :p0
  # participants: atoms for the *other* participants, e.g. [:p1, :p2, :p3, :p4]
  # upper: PID notified when this replica learns a decision
  def start(name, participants, upper) do
    peers = Enum.uniq([name | participants])
    n = length(peers)

    # Majority calculation
    majority = div(n, 2) + 1

    # States
    state = %{
      name: name,
      peers: peers,
      majority: majority,
      upper: upper,
      input: nil,
      promised: 0,
      accepted_ballot: 0,
      accepted_value: nil,
      decided: false,
      ballot_seq: 0
    }

    # Spawn and register pid process
    pid = spawn(fn -> loop(state) end)
    Process.register(pid, name)

    case :global.register_name(name, pid) do
      :yes -> :ok
      :no -> :global.unregister_name(name)
    end

    pid
  end

  # Store this replica's preferred value.
  def propose(pid, val) do
    send(pid, {:propose, val})
    :ok
  end

  # Tell this replica to begin trying to get consensus.
  def start_ballot(pid) do
    send(pid, :start_ballot)
    :ok
  end

"""
Replicas
"""

  defp loop(state) do
    receive do
      {:propose, value} ->
        state =
          if state.decided do
            state
          else
            %{state | input: value}
          end

        loop(state)

      :start_ballot ->
        state =
          if state.decided or is_nil(state.input) do
            state
          else
            begin_ballot(state)
          end

        loop(state)

      # Another process asks us to promise not to accept proposals from lower ballots.
      {:prepare, ballot, proposer} ->
        state =
          if ballot > state.promised do
            send(proposer, {:promise, ballot, state.accepted_ballot, state.accepted_value})
            %{state | promised: ballot}
          else
            send(proposer, {:nack, state.promised})
            state
          end

        loop(state)

      # Another process asks to accept a value.
      {:accept_request, ballot, value, proposer} ->
        state =
          if ballot >= state.promised do
            send(proposer, {:accepted, ballot})
            %{state | accepted_ballot: ballot, accepted_value: value}
          else
            send(proposer, {:nack, state.promised})
            state
          end

        loop(state)

      # A leader has obtained an accept majority and is announcing the value.
      {:decided, value} ->
        state =
          if state.decided do
            state
          else
            send(state.upper, {:decide, value})
            %{state | decided: true, accepted_value: value}
          end

        loop(state)

      unexpected ->
        IO.inspect(unexpected, label: "Paxos #{inspect(state.name)} unexpected message")
        loop(state)
    end
  end

 """
 Leader / Proposing
 """

  defp begin_ballot(state) do
    ballot_seq = state.ballot_seq + 1
    ballot = {ballot_seq, state.name}

    state = %{state | ballot_seq: ballot_seq}
    run_ballot(state, ballot, 0)
  end

  defp run_ballot(state, ballot, attempt) when attempt < @max_retries do
    # Prepare for ballot
    for peer <- state.peers do
      send_to_peer(peer, {:prepare, ballot, self()})
    end

    {promises, state} =
      collect(
        state,
        ballot,
        :promise,
        0,
        deadline()
      )

    if length(promises) >= state.majority do
      # Preserve any value already accepted under a higher ballot.
      value = chosen_value_from_promises(promises, state.input)

      # Accept
      for peer <- state.peers do
        send_to_peer(peer, {:accept_request, ballot, value, self()})
      end

      {acceptances, state} =
        collect(
          state,
          ballot,
          :accepted,
          0,
          deadline()
        )

      if length(acceptances) >= state.majority do
        decide(state, value)
      else
        retry(state, ballot, attempt)
      end
    else
      retry(state, ballot, attempt)
    end
  end

  defp run_ballot(state, _ballot, _attempt) do
    # Give up after repeated failures. Can retry again later.
    state
  end

  defp retry(state, _ballot, attempt) do
    Process.sleep(@retry_delay)
    next_ballot = {state.ballot_seq + 1, state.name}
    state = %{state | ballot_seq: state.ballot_seq + 1}

    run_ballot(state, next_ballot, attempt + 1)
  end

  defp decide(state, value) do
    # Notify the application
    send(state.upper, {:decide, value})

    # Let every replica learn the decision. The message is ignored by those that have already decided on a value.
    for peer <- state.peers do
      send_to_peer(peer, {:decided, value})
    end

    %{state | decided: true, accepted_value: value}
  end

  defp send_to_peer(peer, message) do
    pid =
      if is_atom(peer) do
        :global.whereis_name(peer)
      else
        peer
      end

    if is_pid(pid) do
      send(pid, message)
    end
  end

  defp deadline do
    System.monotonic_time(:millisecond) + @collect_timeout
  end

  # Collect replies until there is a majority, a timeout occurs, or all peers have replied
  defp collect(state, ballot, kind, count, deadline, replies \\ []) do
    remaining = deadline - System.monotonic_time(:millisecond)

    cond do
      count >= state.majority ->
        {replies, state}

      remaining <= 0 ->
        {replies, state}

      true ->
        receive do
          {:promise, ^ballot, accepted_ballot, accepted_value} ->
            if kind == :promise do
              collect(
                state,
                ballot,
                kind,
                count + 1,
                deadline,
                [{:promise, accepted_ballot, accepted_value} | replies]
              )
            else
              collect(state, ballot, kind, count, deadline, replies)
            end

          {:accepted, ^ballot} ->
            if kind == :accepted do
              collect(state, ballot, kind, count + 1, deadline, [:accepted | replies])
            else
              collect(state, ballot, kind, count, deadline, replies)
            end

          {:nack, _higher_promised} ->
            # If another leader has a higher ballot, then abandon the attempt.
            {replies, state}

          {:prepare, prepare_ballot, proposer} ->
            state =
              if prepare_ballot > state.promised do
                send(proposer, {:promise, prepare_ballot, state.accepted_ballot, state.accepted_value})
                %{state | promised: prepare_ballot}
              else
                send(proposer, {:nack, state.promised})
                state
              end

            collect(state, ballot, kind, count, deadline, replies)

          {:accept_request, accept_ballot, value, proposer} ->
            state =
              if accept_ballot >= state.promised do
                send(proposer, {:accepted, accept_ballot})
                %{state | accepted_ballot: accept_ballot, accepted_value: value}
              else
                send(proposer, {:nack, state.promised})
                state
              end

            collect(state, ballot, kind, count, deadline, replies)

          {:decided, value} ->
            state =
              if state.decided do
                state
              else
                send(state.upper, {:decide, value})
                %{state | decided: true, accepted_value: value}
              end

            collect(state, ballot, kind, count, deadline, replies)

          :start_ballot ->
            collect(state, ballot, kind, count, deadline, replies)

          other ->
            collect(state, ballot, kind, count, deadline, replies)
        after
          remaining ->
            {replies, state}
        end
    end
  end

  defp chosen_value_from_promises(promises, fallback) do
    promises
    |> Enum.filter(fn {:promise, accepted_ballot, value} ->
      value != nil and accepted_ballot > 0
    end)
    |> Enum.max_by(fn {:promise, accepted_ballot, _value} -> accepted_ballot end,
      fn -> nil end
    )
    |> case do
      nil -> fallback
      {:promise, _accepted_ballot, value} -> value
    end
  end
end
