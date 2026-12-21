# T4 Q3 — Serialization

I measured **2.4375 CPI** on `Stall` and `Forward` and **2.21875 CPI**
on `EarlyBranch`. All three matched my [prediction](t4-q3.md) in
`ca2f36b`. In each retire log, the eight reads of `mhpmcounter3`
returned 0 through 7. I got a sum of 28 and seven taken branches.

| Variant | First addi retires | Last bnez retires | Loop cycles | Predicted CPI | Measured CPI |
| --- | ---: | ---: | ---: | ---: | ---: |
| Stall | 100 | 177 | 78 | 2.4375 | 2.4375 |
| Forward | 88 | 165 | 78 | 2.4375 | 2.4375 |
| EarlyBranch | 84 | 154 | 71 | 2.21875 | 2.21875 |

I counted both endpoints, from `0x800000a0` on the first pass through
`0x800000ac` on the last. I divided by 32 retired instructions.
Each taken branch cost two flush cycles on `Stall` and `Forward`
and one on `EarlyBranch`. That accounts for all seven cycles saved.

## Where the four other cycles came from

I saw `idle 2` between `addi` and `csrr` and another `idle 2` between
`csrr` and `add` on every pass. I checked the first pass in each
waveform, counting from cycle zero.

| Variant | serial_wait | behind_serial | Event 8 in MEM |
| --- | --- | --- | --- |
| Stall | 99–100 | 102–103 | 101–102, 104–105 |
| Forward | 87–88 | 90–91 | 89–90, 92–93 |
| EarlyBranch | 83–84 | 86–87 | 85–86, 88–89 |

On `Stall`, I saw `csrr t1,mhpmcounter3` wait in ID while `addi`
moved through EX and MEM in cycles 99 and 100. It left ID in
cycle 101. The next instruction, `add s1,s1,t1`, waited for the
CSR read to commit in cycle 103 and left ID in cycle 104.

Even an instruction that did not read `t1` would have waited for
that commit. I saw each bubble count two cycles later in MEM.
All eight passes gave me `8 × 4 = 32` other cycles and zero
load-use stalls.

## Checking the raw counts

| Variant | mcycle | minstret | Event 4 | Event 5 | Event 8 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Stall | 83 | 33 | 0 | 14 | 36 |
| Forward | 83 | 33 | 0 | 14 | 36 |
| EarlyBranch | 76 | 33 | 0 | 7 | 36 |

On `Stall`, the start write to `mcountinhibit` retired in cycle 97.
I counted two other cycles before the first `addi` and two after
the last `bnez`. The stop write itself retired in cycle 180 and
still counted. I found the same five extra cycles and one extra
instruction on all three variants.

```text
Stall and Forward   (83 − 5) / (33 − 1) = 78 / 32 = 2.4375
EarlyBranch         (76 − 5) / (33 − 1) = 71 / 32 = 2.21875
```

## Experiment Commands

```sh
cd 4-pipeline
make -C ../software csrloop ARCH=rv32im_zicsr
mkdir -p ../build/t4q3
for v in Stall Forward EarlyBranch; do
  p=../build/t4q3/$v
  make sim VARIANT=$v ELF=../build/sw/mycpu/rv32im_zicsr/csrloop.elf \
    SIM_ARGS="+retire-log=$p.retire +trace=$p.fst +obs-trace=$p.obs \
      +obs-task=T4 +obs-variant=$v"
done
```
