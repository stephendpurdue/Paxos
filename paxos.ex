defmodule Paxos do

	# name: A unique atom name for the Paxos process (e.g. :p0)
	# participants: Names of the other participants :p0, [:p1, :p2, :p3, :p4]
	# upper: pid of the app process to notify on decision
	def start(name, participants, upper) do
		# Enumerates through peers, majority is 2n + 1.
		peers = Enum.uniq([name | participants])
		n = length(peers)
		majority == div(n, 2) + 1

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
			ballot_num: 0
		}

		# Spawns process and registers pid
		pid = spawn(fn -> loop(state) end)
		Process.register(pid, name)
		pid

	end


	def propose(pid, val) do
		send(pid, {:propose, val})
		:ok
	end


	def start_ballot(pid) do
		send(pid, :start_ballot)
		:ok
	end

	# Keeps all processes in a loop so it doesn't break before.
	defp loop(state) do
	  recieve do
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
					  start_ballot(state)
					end

				loop(state)

			# Another process asks for promise and not to accept from lower ballots.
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

			# Another asks to accept a value.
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


			# Check if consensus has been reached / value has been decided
			{:decided, value} ->
				state =
					if state.decided do
						state
					else
					  send(state.upper, {:decided, value})
					  %{state | decided: true, accepted_value: value}
					end

				loop(state)

			# Handles unexpected values
			unexpected ->
				IO.inspect(unexpected, label: "Paxos #{inspect(state.name)} unexpected value")
				loop(state)

	  end
	end

end
