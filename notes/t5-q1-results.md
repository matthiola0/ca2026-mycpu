# T5 Q1 — The price of the bus

I measured **1,687,001 HPM cycles on EarlyBranch**, six more than
I [predicted](t5-q1.md) in `e3c31fb`. All six were in event 8.
On Forward, all counts matched. Both runs used the same DureMark
ELF as T4 and returned the checksum `1111990183`.

| Counter | EarlyBranch predicted | Measured | Forward predicted | Measured |
| --- | ---: | ---: | ---: | ---: |
| hpm_cycles | 1,686,995 | 1,687,001 | 1,736,616 | 1,736,616 |
| hpm_instret | 921,147 | 921,147 | 921,147 | 921,147 |
| Event 1 — Divider busy | 0 | 0 | 0 | 0 |
| Event 2 — Taken branch or jump | 142,033 | 142,033 | 142,033 | 142,033 |
| Event 3 — Trap taken | 0 | 0 | 0 | 0 |
| Event 4 — Load-use stall | 163,009 | 163,009 | 59,183 | 59,183 |
| Event 5 — Flush bubble | 130,619 | 130,619 | 284,066 | 284,066 |
| Event 6 — Instruction-side wait | 142,033 | 142,033 | 142,033 | 142,033 |
| Event 7 — Data-side wait | 330,135 | 330,135 | 330,135 | 330,135 |
| Event 8 — Other | 52 | 58 | 52 | 52 |

## Where I counted six cycles twice

I expected the extra fetch cycle to hide one cycle of serialization
on all eight calls to `read_cycle` and `read_instret` on EarlyBranch.
I had already counted six of those calls among the 11,414 redirects
immediately after a RAM access.

| Instruction before the call | Call PC | Times |
| --- | --- | ---: |
| `sw ra,12(sp)` | `0x8000020c` | 3 |
| `lw s2,80(sp)` | `0x80000690`, `0x80000618` | 2 |
| `sw s0,24(sp)` | `0x80000308` | 1 |

I checked two calls in the T5 pipeline trace. The call at
`0x8000027c` reached MEM in cycle 14,821. When `rdinstreth`
reached ID in cycle 14,822, MEM was empty and the read issued
immediately.

At `0x8000020c`, the store held MEM in cycle 14,863 and kept
the call in EX. In cycle 14,865, `rdcycleh` was in ID while the
call was still in MEM. I saw `decode_stall` stay high for that
cycle and fall in cycle 14,866. The data wait hid the flush, but
the CSR read still had to wait for the call to commit.

Only two calls saved a serialization cycle. That gives me
`60 − 2 = 58` other cycles. On Forward the call redirects in EX
once MEM is free. The two flush cycles already cover the wait
for the call, so event 8 stayed at 52.

## What changed from T4

I matched all 921,147 retired PCs and instructions between the HPM
markers on each variant. I saw no traps or divider waits. The
same dependencies cost the same number of load-use stalls.

I counted 256,236 loads and 73,899 stores. Each added one data
wait, giving me 330,135 cycles. Each of the 142,033 redirects
added one instruction wait. Forward kept both flush bubbles per
redirect. On EarlyBranch I counted `142,033 − 11,414 = 130,619`
flush bubbles after the overlap with data waits.

```text
EarlyBranch   1,226,249 + 330,135 + 142,033 − 11,414 − 2 = 1,687,001
Forward       1,264,448 + 330,135 + 142,033              = 1,736,616
```

## Experiment Commands

```sh
cd 5-soc
mkdir -p ../build/t5q1-t5
for v in EarlyBranch Forward; do
  make sim RAM_WAIT=0 ARCH=rv32im_zicsr VARIANT=$v \
    ELF=../build/sw/mycpu/rv32im_zicsr/duremark.elf \
    SIM_ARGS=+retire-log=../build/t5q1-t5/$v.retire
done

make sim RAM_WAIT=0 ARCH=rv32im_zicsr VARIANT=EarlyBranch \
  ELF=../build/sw/mycpu/rv32im_zicsr/duremark.elf \
  SIM_ARGS="+obs-trace=../build/t5q1-t5/calls.obs +obs-task=T5 \
    +obs-variant=EarlyBranch +obs-cycles=25000"
```
