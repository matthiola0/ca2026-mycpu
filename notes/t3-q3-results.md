# T3 Q3 — Counters around my own code

I measured **617 cycles and 73 retired instructions** in build A.
Moving the freeze past one `nop` in build B raised those counts to
**618 and 74**. All ten counters matched my [prediction](t3-q3.md)
in `449d473`. Both calls to `work(1000)` returned `0x00000d2f`.

| Counter | Predicted A | Measured A | Predicted B | Measured B |
| --- | ---: | ---: | ---: | ---: |
| mcycle | 617 | 617 | 618 | 618 |
| minstret | 73 | 73 | 74 | 74 |
| Event 1 — Divider busy | 544 | 544 | 544 | 544 |
| Event 2 — Taken branch or jump | 17 | 17 | 17 | 17 |
| Event 3 — Trap taken | 0 | 0 | 0 | 0 |
| Event 4 — Load-use stall | 0 | 0 | 0 | 0 |
| Event 5 — Flush bubble | 0 | 0 | 0 | 0 |
| Event 6 — Instruction-side wait | 0 | 0 | 0 | 0 |
| Event 7 — Data-side wait | 0 | 0 | 0 | 0 |
| Event 8 — Other | 0 | 0 | 0 | 0 |

## Where the 17 jumps came from

In both retire logs, I counted 16 executions of the `bne` at
`0x8000005c`. The first 15 jumped back to `0x80000050`. The last
fell through to `0x80000060`. Adding the `jal` into `work` and the
`ret` back to `main` gave me `1 + 15 + 1 = 17` for event 2.

## Which instructions counted

I traced the final write to `mcountinhibit` in both logs. In build A,
the CPU wrote `0x7fd` at `0x80000124` and retired the `nop` at
`0x80000128`. In build B (`-DLATE_FREEZE`), I swapped those instructions.

The write itself counted in both runs because the new mask took effect
on the next cycle. Only build B counted the `nop`. It retired in one
cycle without a stall, branch, jump or trap, so all eight events stayed
the same. Both programs still took 13,011 cycles and retired 11,107
instructions overall.

## Checking the partition

I got the same gap in both runs. The 16 divisions accounted for all
`16 × 34 = 544` cycles without a retirement. Events 2 and 3 count
occurrences, so I left them out of the sum.

```text
Build A   617 − 73 = 544
Build B   618 − 74 = 544
Events 1, 4, 5, 6, 7, 8   544 + 0 + 0 + 0 + 0 + 0 = 544
```

## Experiment Commands

```sh
cd 3-csr-trap
make -C ../software hpmloop ARCH=rv32im_zicsr BUILD=../build/t3q3-A
make -C ../software hpmloop ARCH=rv32im_zicsr BUILD=../build/t3q3-B \
  CFLAGS_hpmloop=-DLATE_FREEZE
for b in A B; do
  make sim DIV_LATENCY=34 TICK_DIVISOR=1 \
    ELF=../build/t3q3-$b/sw/mycpu/rv32im_zicsr/hpmloop.elf \
    SIM_ARGS=+retire-log=../build/t3q3-$b/retire.log
done
```
