# T3 Q2 — The tick divisor

With `TICK_DIVISOR=40`, `irqtrap` took **483,993 cycles** and retired
**363,072 instructions**. Both counts matched my [prediction](t3-q2.md)
in `dc54c75`. The biggest change was how long the CPU spent polling
`ticks` after it finished the checksum.

| irqtrap | Measured at 1 | Predicted at 40 | Measured at 40 |
| --- | ---: | ---: | ---: |
| Cycles | 35,528 | 483,993 | 483,993 |
| Instructions retired | 31,550 | 363,072 | 363,072 |
| Interrupts during the checksum | 6 of 8 | 0 of 8 | 0 of 8 |
| First WFI idle cycles | 1,485 | 59,966 | 59,966 |
| Second WFI idle cycles | 1,465 | 59,927 | 59,927 |

## Why the CPU retired 331,522 more instructions

Only one line of the program's output changed. The number of interrupts
during the checksum dropped from six to zero. The checksum stayed at
`88080046`, and both runs counted six ticks before sleeping and two more
while waiting in `wfi`. Both ended with `mie = 0`, `mip.MTIP = 1`, and
no unexpected traps.

At 40 cycles per timer tick, each 1,500-tick period spans 60,000 cycles.
The first read of `mtime` returned 1 at cycle 55, so the first interrupt
arrived at cycle `(1 + 1500) × 40 = 60,040`. By then the checksum had
finished. The next five interrupts arrived 60,000 cycles apart, with
the sixth at cycle 360,040. All six trap records pointed to the branch
in this polling loop.

```asm
80000264: lw    a5,-2028(gp)
80000268: bgeu  a4,a5,80000264
```

I counted each instruction once in the default retire log and 165,771
times at divisor 40. That adds `2 × (165,771 − 1) = 331,540` instructions.
The handler also skipped the three instructions that increment
`in_work` on all six interrupts. Subtracting those 18 instructions
gives exactly the increase in `instret`.

## The two WFI waits

I counted from cycle zero, adding one cycle per instruction or trap
record and the number of cycles shown in each `idle` entry.

| Wait | WFI starts | Idle cycles | WFI retires | Trap |
| --- | ---: | ---: | ---: | ---: |
| First | 360,514 | 59,966 | 420,480 | 420,482 |
| Second | 420,553 | 59,927 | 480,480 | 480,482 |

The timer woke the CPU while global interrupts were disabled. On the
next cycle, `csrs mstatus,a3` enabled interrupts again. That explains
the two-cycle gap between each wakeup and its trap.

Together the waits grew from 2,950 to 119,893 idle cycles. The other
1,028 cycles without a retirement stayed the same in both runs. They
came from 30 division and remainder instructions in `printf` at 34
extra cycles each, plus eight trap entries. That accounts for the
entire increase in runtime.

```text
 35,528  default cycles
331,522  additional instructions retired
116,943  additional cycles waiting in WFI
-------
483,993  total cycles at divisor 40
```

## Why perf stayed the same

Every output line matched, and the two `perf` retire logs were identical
byte for byte. The program measures `work()` with CPU counters and never
waits for the timer. Changing how often `mtime` advances had no effect
on the instructions it ran.

In both runs, `work()` returned `50cc2483` and took 3,552 cycles for
1,410 retired instructions. The counters recorded 2,142 divider stalls
and 128 taken branches or jumps. All other events were zero. Including
setup and printing, the program took 17,028 cycles and retired 12,846
instructions.

## Cosimulation

All 16 programs passed with divisor 40. The checker uses the same
divisor as the hardware. `ClintModel` keeps track of partial ticks and
advances the timer during idle cycles, so it can reproduce both wakeups
even when a wait starts partway through a tick.

| Program | Records checked | Cycles without a record | Total cycles |
| --- | ---: | ---: | ---: |
| irqtrap | 363,080 | 120,913 | 483,993 |
| perf | 12,846 | 4,182 | 17,028 |

The eight trap entries explain why `irqtrap` has eight more records
than retired instructions. Each trap gets a record of its own.

## Experiment Commands

```sh
cd 3-csr-trap
make -C ../software irqtrap perf ARCH=rv32im_zicsr
for d in 1 40; do
  make verilator TICK_DIVISOR=$d
  for p in irqtrap perf; do
    make sim TICK_DIVISOR=$d ELF=../build/sw/mycpu/rv32im_zicsr/$p.elf \
      SIM_ARGS=+retire-log=$p-$d.log
  done
done
make cosim-programs TICK_DIVISOR=40
```
