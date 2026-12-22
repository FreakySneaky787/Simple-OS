rm -f "$SETUPLIB"
# Everything in /, /tmp, /run, /dev/shm and root's home that was not there before the first check ends up in the ISO (#272)
leftovers > "$VERIFY_TMP/after"
check "the verify hook leaves files behind in the image: $(LC_ALL=C comm -13 "$VERIFY_TMP/before" "$VERIFY_TMP/after" | head -n 5 | tr '\n' ' ')" \
      "! LC_ALL=C comm -13 $VERIFY_TMP/before $VERIFY_TMP/after | grep -q ."
verify_done=1
# A test build (./build_iso.sh --test, tools/lib.sh): the failed checks are in the log, the build goes on. Never the "OK"
# of a normal build – that one may be released
if [ "${verify_report:-0}" = 1 ]; then echo "Simple OS verify: finished (test build)"; exit 0; fi
[ "$fail" -eq 0 ]
echo "Simple OS verify: OK"
