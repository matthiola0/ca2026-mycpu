# T2 Q3 — Following a division through the CPU

The divider accepted `div s11, s11, a7` in **cycle 8,608** and returned
the result in **cycle 8,642**, exactly as I [predicted](t2-q3.md) in
commit `312c031`. The operands were 34 and 1, so `s11` held 34 both
before and after the division. The write enable showed when the CPU
actually wrote the result.

## From request to response

I traced the second divider request from my 34-cycle QR run. Before
the request, the retire log contained 8,574 instructions and 34 idle
cycles from the first division operation. That put the request at
cycle 8,608. I started the trace eight cycles earlier.

![GTKWave overview showing the request at cycle 8608 and the response at cycle 8642](images/t2-q3/overview.png)

The two yellow markers are 34 cycles apart. I checked every cycle
between them. The PC stayed at `0x80000DA4` through the response, and
`regs_io_wen` stayed low until the result was ready.

| Event | Predicted cycle | Observed cycle | PC | Write enable |
| --- | ---: | ---: | --- | ---: |
| Request accepted | 8,608 | 8,608 | `0x80000DA4` | 0 |
| Setup | 8,609 | 8,609 | `0x80000DA4` | 0 |
| All 32 iterations | 8,610–8,641 | 8,610–8,641 | `0x80000DA4` | 0 |
| Response and write-back | 8,642 | 8,642 | `0x80000DA4` | 1 |
| Next instruction | 8,643 | 8,643 | `0x80000DA8` | 0 |

At cycle 8,608, `io_req_valid` and `io_req_ready` were both high.
The CPU kept the same instruction at the PC, so `io_req_valid`
stayed high. The divider lowered `io_req_ready` while it was busy,
which prevented it from accepting the same request twice.

## Checking the first two iterations

![GTKWave close-up of setup and the first two quotient shifts](images/t2-q3/steps.png)

The cycle numbers below show when each new value became visible.
For example, setup ran in cycle 8,609, and I read its result in
cycle 8,610.

| Step completed | Cycle | Predicted quotient | Observed quotient | Observed remainder | Count |
| --- | ---: | --- | --- | --- | ---: |
| Setup | 8,610 | `0x00000022` | `0x00000022` | `0x00000000` | 0 |
| Iteration 1 | 8,611 | `0x00000044` | `0x00000044` | `0x00000000` | 1 |
| Iteration 2 | 8,612 | `0x00000088` | `0x00000088` | `0x00000000` | 2 |

At setup, `quotient` held the dividend, `0x22`. Its top bit was zero,
so shifting that bit into the remainder gave zero. Subtracting the
divisor would give −1. The divider kept the remainder at zero and
shifted a zero into the low end of `quotient`, giving `0x44`.
The top bit of `0x44` was also zero, so the second iteration produced
`0x88` and left the remainder at zero again. Both steps matched the
hand calculation.

## When the CPU wrote the result

![GTKWave close-up of the last iteration, register write and PC change](images/t2-q3/finish.png)

The last iteration ran in cycle 8,641. In cycle 8,642, the five-bit
counter wrapped from 31 to 0, the quotient was `0x22`, and the
remainder was zero. The divider asserted `io_resp_valid` in the same
cycle that the CPU asserted `regs_io_wen` and `io_retire_valid`.
The write data was `0x00000022`. One cycle later, the PC advanced to
`0x80000DA8` and the CPU executed `sw t1, 4(sp)`.

## What would happen without the execute check?

The trace shows why `CPU.scala` uses `served && execute.io.done`.
A division needs no data memory access, so `served` is already true
when the divider accepts the request. With just `served`, the CPU
would retire the instruction and enable the register write in cycle
8,608, while the result was still invalid. The next store could then
run in cycle 8,609, 34 cycles early.

I would expect the first failing check in `T2CpuSpec` to be the one
for `retire.valid`. It checks for early retirement before checking the
write enable, and the PC would still be correct in the request cycle.
`StallSpec` should also catch the missing wait. I only ran the original
RTL, so these are predictions for the faulty version.

## Experiment Commands

```sh
cd 2-rv32im
make -C ../software qrcode ARCH=rv32im QR_TEXT='MYCPU P76141194 490' BUILD=../build/q1
make sim DIV_LATENCY=34 ELF=../build/q1/sw/mycpu/rv32im/qrcode.elf \
  SIM_ARGS="+trace=q3.fst +trace-start=8600 +retire-log=q3.retire"
gtkwave q3.fst
```
