# GOLDENBAND's rules in PARENA (stdlib/goldenband): a servo as its maker measures it, the dynamics of a four-legged robot, running a trained
# policy, and how such a robot is driven. Strict flags, ASan + UBSan. Consumer: GOLDENBAND src/gquad.c, and through it SHANKPIT's robot dogs.
.PHONY: test-goldenband
test-goldenband: build
	./parena build stdlib/tensor/f32.prn stdlib/goldenband/servo.prn stdlib/goldenband/quad_dyn.prn stdlib/goldenband/tree_dyn.prn stdlib/goldenband/policy.prn stdlib/goldenband/quad_gait.prn -o tests/test_goldenband_gen.c
	gcc -std=c99 -Wall -Wextra -pedantic -Werror -ffp-contract=off -O1 -g -fsanitize=address,undefined -Iruntime -Itests \
		tests/test_goldenband.c runtime/parena_runtime.c -o /tmp/test_goldenband_bin -lm
	/tmp/test_goldenband_bin
