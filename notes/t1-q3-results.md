# T1 Q3 — Counting Dhrystone loops

Both runs passed the Dhrystone checks and printed **489 cycles per loop**.
As I [predicted before the runs](t1-q3.md) in commit `7778f82`, the gap
between `perf: cycles` and `perf: instret` stayed the same. In both runs,
the cycle count was one higher.

| LOOPS | perf: cycles | perf: instret | perf: cycles/loop | Whole program cycles | Whole program instret |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 200 | 97,883 | 97,882 | 489 | 129,518 | 129,518 |
| 1,400 | 684,683 | 684,682 | 489 | 717,335 | 717,335 |

## Cost per iteration and fixed overhead

I used `perf: cycles` because it covers the timed region. The whole
program also spends time setting up the benchmark and printing results.

The longer run took 586,800 more cycles for 1,200 extra iterations.
Assuming both runs have the same fixed overhead, subtracting their
cycle counts cancels it out.

```text
Cycles per iteration = (684,683 - 97,883) / (1,400 - 200) = 489
Fixed overhead       = 97,883 - 200 × 489 = 83 cycles
```

That gives **T(N) = 489N + 83**. The shorter run spreads those 83 cycles
over fewer iterations, so its average is slightly higher. It comes to
489.415 cycles per loop for 200 iterations and about 489.059 for 1,400.
As expected, the difference disappears when `MycpuReport()` uses integer
division. Both averages round down to 489.

## Why the counters differ by one

The whole-program totals show that the CPU retired one instruction per
cycle. To see why the timed region gave different counts, I looked up
the SimCtrl reads in the 200-iteration retire log. I counted only
instruction records, starting at 1.

| Read | SimCtrl address | Start record | End record |
| --- | --- | ---: | ---: |
| `CYCLE_LO` | `0x10001008` | 11,052 | 108,935 |
| `INSTRET_LO` | `0x10001010` | 11,092 | 108,974 |

There were **39 instructions between the reads** before the loop and
**38** after it. The instruction counter was sampled 40 cycles after
the cycle counter at the start, but only 39 cycles later at the end.
That made the interval measured by `INSTRET` one cycle shorter.

```text
CYCLE_LO:    108,935 - 11,052 = 97,883
INSTRET_LO:  108,974 - 11,092 = 97,882
```

The 1,400-iteration log had the same 39 and 38 intervening instructions.
The extra iterations extended both intervals equally, so the difference
stayed at one.

## Experiment Commands

```sh
cd 1-single-cycle
make -C ../software dhrystone LOOPS=200 BUILD=../build/loops200
make sim ELF=../build/loops200/sw/mycpu/rv32i/dhrystone.elf \
  SIM_ARGS=+retire-log=../build/loops200.retire

make -C ../software dhrystone LOOPS=1400 BUILD=../build/loops1400
make sim ELF=../build/loops1400/sw/mycpu/rv32i/dhrystone.elf \
  SIM_ARGS=+retire-log=../build/loops1400.retire

grep '^pc=' ../build/loops200.retire | grep -nE 'mem=r:100010(08|10):'
grep '^pc=' ../build/loops1400.retire | grep -nE 'mem=r:100010(08|10):'
```
