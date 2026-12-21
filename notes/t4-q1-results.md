# T4 Q1 — Wait states

I ran Dhrystone on `EarlyBranch` with `I_WAIT=2` and `D_WAIT=1`.
CPI rose from **1.323 to 1.994**. Both wait counts matched my
[prediction](t4-q1.md) in `c03f9be`, but I counted **20,502 cycles**
twice.

| Dhrystone (`rv32im_zicsr`) | Measured at 0/0 | Predicted at 2/1 | Measured at 2/1 |
| --- | ---: | ---: | ---: |
| Cycles | 321,538 | 505,047 | 484,545 |
| Instructions retired | 243,020 | 243,020 | 243,020 |
| CPI | 1.323 | 2.078 | 1.994 |
| Event 2 — Taken branch or jump | 43,509 | 43,509 | 43,509 |
| Event 4 — Load-use stall | 35,000 | 35,000 | 35,000 |
| Event 5 — Flush bubble | 43,509 | 43,509 | 23,009 |
| Event 6 — Instruction-side wait | 0 | 87,018 | 87,018 |
| Event 7 — Data-side wait | 0 | 96,503 | 96,503 |

## Why I lost 20,500 fewer cycles to flushes

I matched the PCs in both T4 retire logs between the two reads of
`rdcycle` at `0x80000048`. I counted 21,500 redirects immediately
after a RAM access. This pair in `strcpy` alone accounted for 15,000.

```asm
80000b28: sb    a4,-1(a5)
80000b2c: bnez  a4,80000b1c
```

The store reached MEM one cycle after the branch redirected fetch.
While MEM waited for the store, EX held the branch and could not
take the flush bubble. The CPU counted that cycle as a data wait.
I counted 58,000 loads and 38,503 stores, so I got all 96,503
data waits I expected.

In 1,000 cases the branch needed the load result. The `beqz` in
`Proc1` and the `bnez` in `strcmp` each waited in ID 500 times.
By the time they redirected fetch, the load had finished.
That left `21,500 − 1,000 = 20,500` overlaps, exactly the drop
from 43,509 to 23,009 flush bubbles.

## Where the last two cycles went

I found only two more gaps that grew by one cycle less than I
predicted. I counted the `idle` cycles between each `jal` and the
first CSR read at its target.

| Call | First instruction | Idle at 0/0 | Idle at 2/1 |
| --- | --- | ---: | ---: |
| `8000081c: jal read_instret` | `80000058: rdinstreth a1` | 2 | 3 |
| `800008e8: jal read_cycle` | `80000044: rdcycleh a1` | 2 | 3 |

With zero waits, the CSR read spent one cycle in ID waiting for
the call to leave MEM after the flush. With two fetch waits, the
call had already left MEM when the CSR read reached ID. Each gap
grew by one cycle instead of two. That gave me
`505,047 − 20,500 − 2 = 484,545` cycles.

## Was a fetch depth of four enough?

I got `87,018 / 43,509 = 2` instruction waits per redirect.
That accounts for every instruction wait. With two requests in
flight, one word in the queue and one free slot, I could still
issue a request every cycle on straight-line code.

## Checking the partition

The HPM markers covered all four counter calls. I saw the same
change from `idle 2` to `idle 3` at `0x8000080c` and `0x800008f4`,
outside the timed interval. That explains why event 8 fell from
32 to 28 even though only two of those cycles affected CPI.

```text
HPM cycles − instructions   484,599 − 243,041 = 241,558
Events 1, 4, 5, 6, 7, 8     0 + 35,000 + 23,009 + 87,018 + 96,503 + 28 = 241,558
```

## Experiment Commands

```sh
cd 4-pipeline
make bench-one I_WAIT=2 D_WAIT=1 VARIANT=EarlyBranch \
  BENCH_OUT=../build/q1.csv

make sim VARIANT=EarlyBranch I_WAIT=0 D_WAIT=0 \
  ELF=../build/sw/mycpu/rv32im_zicsr/dhrystone.elf \
  SIM_ARGS=+retire-log=../build/q1-0.retire
make sim VARIANT=EarlyBranch I_WAIT=2 D_WAIT=1 \
  ELF=../build/sw/mycpu/rv32im_zicsr/dhrystone.elf \
  SIM_ARGS=+retire-log=../build/q1-2.retire
```
