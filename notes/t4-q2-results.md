# T4 Q2 — One hazard, three variants

I ran `branchgap` on all three variants. Each run printed
`branchgap: 8 iterations, 4 fall-throughs` and exited with code 0.
The assigned `add; nop; nop; beq` sequence had **no stalls**.
All six loop totals matched my [prediction](t4-q2.md) in `4f17112`.

| Variant | Predicted stalls | Measured stalls | Predicted flush cycles | Measured flush cycles |
| --- | ---: | ---: | ---: | ---: |
| Stall | 16 | 16 | 22 | 22 |
| Forward | 0 | 0 | 22 | 22 |
| EarlyBranch | 8 | 8 | 11 | 11 |

## Counting idle cycles in the retire logs

I counted from the first `add` at `0x8000005c` through the eighth
`bne` at `0x8000007c`. I counted the `idle` cycles before each
branch as stalls and those between a taken branch and its target
as flush cycles.

| Branch | Variant | Stall cycles | Flush cycles |
| --- | --- | ---: | ---: |
| `beq` | Stall | 0 | 8 |
| `beq` | Forward | 0 | 8 |
| `beq` | EarlyBranch | 0 | 4 |
| `bne` | Stall | 16 | 14 |
| `bne` | Forward | 0 | 14 |
| `bne` | EarlyBranch | 8 | 7 |

The `beq` jumped to `0x80000070` on passes 1, 3, 5 and 7.
The `bne` jumped back to `0x8000005c` seven times. I saw `idle 2`
after each taken branch on `Stall` and `Forward`, and `idle 1`
on `EarlyBranch`. The last `bne` still waited for `t0` on `Stall`
and `EarlyBranch`, but had no idle cycles after it.

## When the branches left ID

I plotted the first pass from the three FST traces. I shortened
the `io_obs_pipe_` signal names and shaded the cycles when
`loadUseStall` was high.

![First pass on all three variants, with stalls at cycles 62–63 and 45](images/t4-q2/branchgap.png)

I saw `beq` at `0x80000068` in ID for just one cycle on each
variant (56, 44 and 40). The two nops were in EX and MEM, so
`add` had already reached WB.

On `Stall`, I saw `bne` stay at `0x8000007c` while the decrement
moved through EX in cycle 62 and MEM in cycle 63. The branch
left ID in cycle 64 when WB wrote `t0`. In cycle 65,
`decode_stall` rose again, but ID held the wrong-path instruction
at `0x80000080`. I counted a flush because `decode_flush` was
high and `loadUseStall` was low.

On `Forward`, the branch left ID in cycle 50 and used the
forwarded result in EX in cycle 51. On `EarlyBranch`, it waited
in ID in cycle 45 and redirected fetch in cycle 46, as soon as
the decrement reached MEM.

## Experiment Commands

```sh
cd 4-pipeline
make -C ../software branchgap ARCH=rv32im_zicsr
mkdir -p ../build/t4q2
for v in Stall Forward EarlyBranch; do
  p=../build/t4q2/$v
  make sim VARIANT=$v ELF=../build/sw/mycpu/rv32im_zicsr/branchgap.elf \
    SIM_ARGS="+retire-log=$p.retire +trace=$p.fst +obs-trace=$p.obs \
      +obs-task=T4 +obs-variant=$v"
done
```
