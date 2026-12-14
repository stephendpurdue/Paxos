cd "$(dirname "$0")/.."
killall -9 beam.smp 2>/dev/null
/bin/rm -f *.beam
elixir --sname coord test/test_script_local.exs
