# T1 Q1 — UART timing at dividers 12 and 24

## Results for divider 12

Both versions of `strings` printed the expected 232 bytes and exited with
code 0. Switching from SimCtrl to UART added 15,223 cycles and 15,223
retired instructions, consistent with the [original prediction](t1-q1.md)
in commit `e07eaa4`.

| Console | Cycles | Instructions retired | CPI |
| --- | ---: | ---: | ---: |
| SimCtrl | 33,624 | 33,624 | 1.00 |
| UART, divider 12 | 48,847 | 48,847 | 1.00 |

Why did CPI stay at 1.00? When the transmit FIFO was full, the CPU kept
checking for space. It still retired one instruction per cycle, so the
extra time came from running more instructions. There was no sign of a
store stall.

### Experiment Commands

```sh
cd 1-single-cycle
make verilator UART_DIVIDER=12
make -C ../software strings
make -C ../software strings CONSOLE_UART=1 BUILD=../build/uart
make sim UART_DIVIDER=12 ELF=../build/sw/mycpu/rv32i/strings.elf
make sim UART_DIVIDER=12 ELF=../build/uart/sw/mycpu/rv32i/strings.elf \
  SIM_ARGS="+uart-log=uart-output.txt +retire-log=uart-retire.log"
cmp uart-output.txt ../software/programs/strings/expected.txt
```

### Where the extra instructions came from

The retire log shows that `uart_putc()` read `STATUS` 2,009 times but wrote
to `TXDATA` only 232 times. The FIFO was full on 1,777 of those reads.
Each time, the branch at `0x80001354` jumped back to the load at
`0x8000133c`, adding seven instructions.

Those retries account for 1,777 × 7 = 12,439 extra instructions. That
leaves 2,784, or 12 per character. Some of that overhead comes from
checking `STATUS` before each write, even when the FIFO has room.

## Prediction for divider 24

Based on the divider 12 trace, I expect **72,094 cycles and 72,094 retired
instructions** at divider 24. I haven't run this configuration yet.

Each UART frame has one start bit, eight data bits, and one stop bit.
Doubling the divider doubles the time to send a frame from 120 to 240
cycles. The transmitter needs one more cycle to accept the next byte,
so the minimum time between frame starts goes from 121 to 241 cycles.

The CPU can keep working while the UART sends a byte. To estimate how
much longer the program will take, I need to count how often the CPU
will find the FIFO full.

### Estimating the number of retries

Subtracting the retries from the first run leaves 48,847 − 12,439 = 36,408
instructions. This includes one successful status check per byte. I used
that as a baseline and replayed all 232 writes in order, keeping the time
the program spent on other work between writes.

1. Start with the cycle when the CPU would first check `STATUS` for each
   byte if it never had to retry. Add seven cycles for each retry predicted
   for earlier bytes.
2. The FIFO holds eight bytes. For byte 9, the CPU can see a free slot
   one cycle after the transmitter takes byte 1. The same rule applies
   to byte 10 and byte 2, and so on. If the FIFO is still full, the CPU
   checks again every seven cycles.
3. The CPU writes the byte seven cycles after a successful check. The
   next frame can start once the byte is available (one cycle after the
   write) and at least 241 cycles have passed since the previous frame
   started. Using the later of these two times accounts for periods when
   the FIFO is empty.

With a 121-cycle interval, this calculation reproduces the timing of all
232 stores at divider 12. With a 241-cycle interval, it predicts 5,098
retries. Assuming the rest of the program executes the same instructions
and the CPU never stalls, both counters should reach **36,408 + 5,098 × 7
= 72,094**.
