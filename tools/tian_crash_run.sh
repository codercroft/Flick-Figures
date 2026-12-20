#!/bin/sh
# Runs the Tian Tian cinematic regression test and fails on any script error that comes from the cinematic or the ability.
# usage: sh tools/tian_crash_run.sh   (about 2 minutes)
export XDG_DATA_HOME=${XDG_DATA_HOME:-/tmp/xdg_t}
godot --headless --fixed-fps 60 -s tools/tian_crash_test.gd > /tmp/tian_crash.log 2>&1
code=$?
if grep -A1 "SCRIPT ERROR" /tmp/tian_crash.log | grep -q "tian_"; then
	echo "script errors in the cinematic:"; grep -A1 "SCRIPT ERROR" /tmp/tian_crash.log | grep -B1 "tian_"
	code=1
fi
grep "FAIL\|ALL OK" /tmp/tian_crash.log
exit $code
