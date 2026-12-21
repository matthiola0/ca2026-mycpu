# T2 Q2 — When is libgcc faster than the divider?

I ran both builds of Dhrystone with `LOOPS=1300` on the same 34-cycle
model. Both passed. RV32IM saved **3,900 cycles in the timed region**
and **7,332 cycles over the whole program**.

## Comparing the two builds

Both `perf: cycles` counts matched my [prediction](t2-q2.md) in commit
`e5dc511`.

| Build | Predicted cycles | Measured perf: cycles | Cycles per loop | Whole program cycles | Whole program instret |
| --- | ---: | ---: | ---: | ---: | ---: |
| RV32I | 635,783 | 635,783 | 489 | 668,403 | 668,403 |
| RV32IM | 631,883 | 631,883 | 486 | 661,071 | 659,507 |

The speedup in the timed region was only 1.0062×. Although `Proc0()`
contains a division in the C source, the loop overwrites `IntLoc2`
before it uses the result again. The compiler removed that calculation.
There were no divider stalls between the two benchmark markers.

The saving came from `Proc8()`, which ran 1,300 times in each build.
RV32I used five shifts and adds to multiply an array index by 204.
RV32IM loaded 204 and used one `mul`. That brought the instruction
count for each call down from 28 to 25. Those three cycles per call
account for the entire difference of **1,300 × 3 = 3,900 cycles**.

The whole program saved another 3,432 cycles outside the timed region.
After the timer stopped, `MycpuReport()` calculated and printed the
results. All 46 hardware divisions and remainders occurred after the
stop marker. Their stalls account for the full gap between the RV32IM
cycle and instruction counts.

```text
661,071 − 659,507 = 1,564 = 46 × 34
```

## Matching a division in the two retire logs

I originally planned to follow `1300 / 10` as the program printed the
number of passes. I found that call in RV32I, but there was no matching
`divu` in RV32IM. Instead, I followed the conversion of the cycle counts
635783 and 631883. As `printf()` removed digits from the right, both
numbers eventually reached 63, then 6.

For **63 / 10**, the RV32IM instruction at `0x800012A0` was
`divu a0, a0, s3`. I traced the last writes to the two source registers
before the division. The following excerpts show the relevant fields.

```text
pc=8000166c  rd=19  val=0000000a    s3 = 10
pc=800012a0  rd=10  val=0000003f    a0 = 63 from the previous division
idle 34
pc=800012a0  rd=10  val=00000006    a0 = 6
```

In RV32I, the caller put 63 in `a0` and 10 in `a1`. The `jal` at
`0x800012EC` called `__udivsi3`, labeled `__hidden___udivsi3` in this
build. I counted **40 retired instructions** from the entry at
`0x80002278` through the `ret` at `0x800022BC`, including repeated
visits to the loop. The call itself took one more cycle.

| Operands | Instructions inside libgcc | Software cycles including the call | Hardware cycles |
| --- | ---: | ---: | ---: |
| 63 / 10 | 40 | 41 | 35 |
| 6 / 10 | 12 | 13 | 35 |

## Why software won on the next digit

For **6 / 10**, the divisor was already larger than the dividend.
The routine skipped the left shifts, checked one quotient bit and
returned zero. For 63 / 10, it first shifted 10 up to 80, then worked
back down through 40, 20 and 10. The relative sizes of the operands
determine how far the divisor has to shift. Each successful subtraction
also adds work. The hardware took 34 waiting cycles and one retirement
cycle in both cases.

I also checked **3 / 10** from my prediction in a separate test.
The RV32I program took 17 cycles and the RV32IM program took 39.
Both used two instructions to load the operands and two to exit.
Subtracting those four cycles leaves **13 for software and 35 for
hardware**, exactly as predicted.

## Experiment Commands

```sh
cd 2-rv32im
make -C ../software dhrystone LOOPS=1300 ARCH=rv32i BUILD=../build/q2
make -C ../software dhrystone LOOPS=1300 ARCH=rv32im BUILD=../build/q2

make sim DIV_LATENCY=34 ELF=../build/q2/sw/mycpu/rv32i/dhrystone.elf \
  SIM_ARGS=+retire-log=rv32i.retire
make sim DIV_LATENCY=34 ELF=../build/q2/sw/mycpu/rv32im/dhrystone.elf \
  SIM_ARGS=+retire-log=rv32im.retire
```
