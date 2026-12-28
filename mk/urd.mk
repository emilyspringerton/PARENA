# URD, the time series database (stdlib/tsdb). See scripts/build_urd.sh for what it needs.
.PHONY: urd urd-windows test-urd
urd: .parena-bootstrap
	PARENA_BIN=./.parena-bootstrap scripts/build_urd.sh linux build/urd
urd-windows: .parena-bootstrap
	PARENA_BIN=./.parena-bootstrap scripts/build_urd.sh windows build/urd
test-urd: urd
	python3 tests/tsdb/run.py build/urd/urd
