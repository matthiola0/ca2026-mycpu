# T3 Q1 — Where does the timer land?

All six interrupts during the checksum caught the CPU partway through
`divu`. The first one cost 22 cycles and the next five cost 24 each,
just as I [predicted](t3-q1.md) in `d866a24`. The checksum still came
out to `0xc27a8c07`, so restarting those divisions gave the right result.

## The first three interrupts

I counted cycles from zero, adding one for each instruction or trap
record and the full count for each `idle` entry. With one timer tick
per cycle, the low words written to `mtimecmp` gave me the first three
deadlines. They were `0x41e`, `0x82d`, and `0xc3c`. The CPU took each
interrupt on the cycle the timer reached its deadline.

| Interrupt | Predicted trap | Timer match | Actual trap | Cycles lost | Retry starts | DIVU retires |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1054 | 1054 | 1054 | 22 | 1123 | 1157 |
| 2 | 2093 | 2093 | 2093 | 24 | 2162 | 2196 |
| 3 | 3132 | 3132 | 3132 | 24 | 3201 | 3235 |

The 1,039-cycle spacing makes sense once I look at when the handler
reads the timer. After the first trap at cycle 1054, it read 1093
from `mtime` and added 1,000. That set the next deadline to 2093.

## What happened to the interrupted division?

The last instruction to retire before each trap was `add a5,a5,a6`
at `0x80000240`. The next instruction was `divu a3,a5,a4` at
`0x80000244`. All three traps had the same record in the retire log.

```text
pc=80000244 inst=00000000 next=80000044 rd=0 val=00000000 mem=- csr=- trap=80000007:00000000 halt=0 mip=00000080
```

For the first interrupt, the division started at cycle 1032. The
`idle 22` entry just before the trap accounts for the work lost when
the CPU jumped to `0x80000044`. The trap record has `inst=00000000`
because the division had yet to retire.

Here is what followed the first `mret` at cycle 1122.

```text
idle 34
pc=80000244 inst=02e7d6b3 next=80000248 rd=13 val=03fc7c72 mem=- csr=- trap=- halt=0 mip=-
```

The CPU went back to the same PC and spent another 34 cycles waiting.
It wrote the quotient to `a3` on cycle 1157. Counting from 1123 through
1157 gives **35 cycles** for the retry, the full cost of a fresh division.

## The two WFI waits

| Wait | Idle cycles | Timer match and WFI retirement | Trap |
| --- | ---: | ---: | ---: |
| 1 | 984 | 132119 | 132121 |
| 2 | 965 | 133157 | 133159 |

Both traps came two cycles after the timer match. The timer could wake
`wfi` while global interrupts were disabled. On the next cycle,
`csrs mstatus,a2` enabled them again. The CPU then took the interrupt
just before `csrc mstatus,a2` at `0x800002e4`.

## Where the extra cycles went

The program took 136,669 cycles and retired 31,550 instructions.
My prediction accounted for 102,150 of the 105,119 extra cycles.
The two waits explain 1,949 more. I traced the remaining 1,020 to
`printf`, where the number formatting code ran 15 `divu` and 15
`remu` instructions.

| Source | Calculation | Extra cycles |
| --- | ---: | ---: |
| Completed checksum divisions | 3,000 × 34 | 102,000 |
| Discarded work on interrupted divisions | 22 + 5 × 24 | 142 |
| Trap entry | 8 × 1 | 8 |
| WFI waits | 984 + 965 | 1,949 |
| Number formatting | 30 × 34 | 1,020 |
| **Total** | **136,669 − 31,550** | **105,119** |

Each completed division contributes 34 extra cycles because its final
cycle already counts toward `instret`. The handler instructions,
including `mret`, also retired normally.

## Experiment Commands

```sh
cd 3-csr-trap
make -C ../software irqdiv ARCH=rv32im_zicsr BUILD=../build/t3q1
make sim DIV_LATENCY=34 TICK_DIVISOR=1 \
  ELF=../build/t3q1/sw/mycpu/rv32im_zicsr/irqdiv.elf \
  SIM_ARGS=+retire-log=../build/t3q1/irqdiv.log
```
