# T2 Q1 — Counting divisions in the QR encoder

Both models executed **7,765 divisions**, including remainder operations,
for `MYCPU P76141194 490`. None were special cases, as I
[predicted in commit bd0f220](t2-q1.md). The 66-cycle model took
248,480 more cycles and retired exactly the same number of instructions.

## Measuring the cost of a special case

I ran `muldiv` first because it covers both division by zero and signed
overflow. I checked the operands of each division in the retire logs
and counted the idle cycles just before it retired.

| Case | Count per run | Stall cycles per instruction at 34 | Stall cycles per instruction at 66 |
| --- | ---: | ---: | ---: |
| Ordinary division or remainder | 2,486 | 34 | 66 |
| Division by zero | 40 | 1 | 1 |
| Signed overflow | 2 | 1 | 1 |

All 42 special cases had an `idle 1` entry on both models. Each took
one cycle to wait and one to retire, so each added just one cycle to
`cycles - instret`. This matches the early return in the divider's
setup stage.

## Counting divisions from the four totals

I ran the same QR executable on both models. These totals cover the
whole program, including the time spent printing the results.

| Divider latency | Cycles | Instructions retired | Cycles − instructions retired |
| --- | ---: | ---: | ---: |
| 34 cycles | 2,327,496 | 2,063,486 | 264,010 |
| 66 cycles | 2,575,976 | 2,063,486 | 512,490 |

Let N count ordinary divisions and S count special cases. Assuming both
runs executed the same number of each and only the divider stalled the
CPU, the two stall totals give:

```text
34 × N + S = 264,010
66 × N + S = 512,490
```

Each ordinary division costs 32 extra cycles on the slower model.
Special cases cost the same on both, so subtracting the two equations
cancels them out.

```text
N = (512,490 − 264,010) / 32 = 7,765
S = 264,010 − 34 × 7,765 = 0
Total = N + S = 7,765
```

## Checking the retire logs

I decoded the retired instructions to check the count independently.
For example, the first remainder instruction in the 34-cycle run
appears right after 34 idle cycles.

```text
idle 34
pc=80000d84 inst=031de333 next=80000d88 rd=6 val=00000000 mem=- csr=- trap=- halt=0 mip=-
```

| Instruction | 34-cycle model | 66-cycle model |
| --- | ---: | ---: |
| DIV | 1,238 | 1,238 |
| DIVU | 48 | 48 |
| REM | 6,431 | 6,431 |
| REMU | 48 | 48 |
| **Total** | **7,765** | **7,765** |

Every one of these instructions followed an `idle 34` or `idle 66`
entry, depending on the model. Neither log contained an `idle 1` entry.
That confirms both the total and the prediction of zero special cases.

## Why instret stayed the same

I expected the slower divider to increase the cycle count. The part
I was less sure about was whether printing those counts would take
more instructions. Here are the cycle counts that `encode_and_print()`
printed for each error correction level.

| ECC | 34-cycle model | 66-cycle model |
| --- | ---: | ---: |
| L | 513,199 | 567,823 |
| M | 517,588 | 572,276 |
| Q | 522,037 | 576,725 |
| H | 707,888 | 789,296 |

All eight values have six digits. For this input, `printf()` needed
the same number of iterations to convert and print each count. I also
compared the PCs and instruction encodings in the two logs. They matched
in order across all 2,063,486 retired instructions. The extra 248,480
cycles came entirely from waiting 32 more cycles for each of the 7,765
divisions.

## Experiment Commands

```sh
cd 2-rv32im
make -C ../software muldiv ARCH=rv32im
make sim DIV_LATENCY=34 ELF=../build/sw/mycpu/rv32im/muldiv.elf SIM_ARGS=+retire-log=mul34.retire
make sim DIV_LATENCY=66 ELF=../build/sw/mycpu/rv32im/muldiv.elf SIM_ARGS=+retire-log=mul66.retire

make -C ../software qrcode ARCH=rv32im QR_TEXT='MYCPU P76141194 490' BUILD=../build/q1
make sim DIV_LATENCY=34 ELF=../build/q1/sw/mycpu/rv32im/qrcode.elf SIM_ARGS=+retire-log=qr34.retire
make sim DIV_LATENCY=66 ELF=../build/q1/sw/mycpu/rv32im/qrcode.elf SIM_ARGS=+retire-log=qr66.retire

grep '^idle ' mul34.retire mul66.retire qr34.retire qr66.retire | sort | uniq -c
```
