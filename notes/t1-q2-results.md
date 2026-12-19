# T1 Q2 — Running quicksort with 2 MiB of RAM

With `RAM_BYTES=2097152`, the original program stopped on the first stack
store in `main`, just as [predicted in commit 6eedb54](t1-q2.md).
After I changed the RAM size in a copy of the linker script and rebuilt
the program, it sorted all 200 numbers on the same CPU model.

## Prediction and first run

| What I checked | Prediction | Result |
| --- | --- | --- |
| First failing instruction | `sw s1, 20(sp)` | `sw s1, 20(sp)` |
| PC | `0x80000194` | `0x80000194` |
| Stack pointer after allocating 32 bytes | `0x803FFFE0` | `0x803FFFE0` |
| Attempted write address | `0x803FFFF4` | `0x803FFFF4` (calculated below) |
| Outcome | `BadAddress` | `halt=5` (`BadAddress`) |

The simulator exited with **code 69** and printed this last line:

```text
sim: halted: cause=5 (bad-address) pc=0x80000194 cycles=820 instret=819
```

The retire log ends with these two instructions and one idle cycle:

```text
pc=80000190 inst=fe010113 next=80000194 rd=2 val=803fffe0 mem=- csr=- trap=- halt=0 mip=-
pc=80000194 inst=00912a23 next=80000194 rd=0 val=00000000 mem=- csr=- trap=- halt=5 mip=-
idle 1
end cycles=820 instret=819 halt=5
```

The last instruction shows `mem=-` because the store never completed.
To find the address it tried to write, I used the previous record and
the disassembly. At `0x80000190`, `addi sp, sp, -32` wrote `0x803FFFE0`
to register x2 (`sp`). The next instruction, `sw s1, 20(sp)`, added
20 bytes to that value, giving `0x803FFFE0 + 0x14 = 0x803FFFF4`.

The stack was already too high before `main` started.
`software/runtime/link.ld` sets `__stack_top` to the RAM origin plus
its length. With `LENGTH = 4M`, startup code loaded `0x80400000` into
`sp`, even though the last byte of physical RAM was `0x801FFFFF`.
Loading an address into a register worked. The first store through
that register exposed the mismatch.

No device covered `0x803FFFF4`, so `DataBus` immediately returned a
valid response with the error bit set. `MemoryAccess` raised `fault`,
and the CPU halted with cause 5. The harness in `sim/main.cpp` returns
64 plus the halt cause, which explains the exit code of **64 + 5 = 69**.
The outer `make sim` command returned 2 because its recipe failed.

## Fix and verification

I changed one line in a local copy of `link.ld` and linked `quicksort`
against that copy. I kept the RTL and the 2 MiB simulator unchanged.

```diff
-    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 4M
+    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 2M
```

The new stack top was `0x80200000`. This time the same two instructions
put `sp` at `0x801FFFE0` and wrote four bytes at `0x801FFFF4`, exactly
where I expected. The PC advanced to `0x80000198`.

```text
pc=80000190 inst=fe010113 next=80000194 rd=2 val=801fffe0 mem=- csr=- trap=- halt=0 mip=-
pc=80000194 inst=00912a23 next=80000198 rd=0 val=00000000 mem=w:801ffff4:4:00000000 csr=- trap=- halt=0 mip=-
```

The simulator exited with **code 0** after **31,237 cycles** and
**31,237 retired instructions**. The program output matched
`software/programs/quicksort/expected.txt` byte for byte:

```text
n=200 min=-8376441 max=8366059
sorted=1 checksum=0xbbb77bac
```

## Experiment Commands

```sh
# From the repository root
d=$(mktemp -d "$PWD/build/q2-XXXXXX")
suffix="-${d##*/}"
make -C software quicksort ARCH=rv32i
make -C 1-single-cycle verilator RAM_BYTES=2097152 TASK_MODEL_SUFFIX="$suffix"
sim="$PWD/build/t1$suffix/Vsim"
stamp=$(python3 scripts/student-id.py stamp STUDENT_ID task=1 ram_bytes=2097152 uart_divider=16)

# Original program
"$sim" +elf=build/sw/mycpu/rv32i/quicksort.elf +max-cycles=500000000 \
  "+stamp=$stamp" "+retire-log=$d/original.retire"
echo "Harness exit code: $?"
tail -4 "$d/original.retire"

# Rebuild with the smaller RAM layout
sed 's/LENGTH = 4M/LENGTH = 2M/' software/runtime/link.ld > "$d/link.ld"
make -C software quicksort ARCH=rv32i BUILD="$d" \
  LDFLAGS="-march=rv32i -mabi=ilp32 -nostdlib -static -T $d/link.ld -Wl,--no-warn-rwx-segments"
stamp=$(python3 scripts/student-id.py stamp STUDENT_ID task=1 ram_bytes=2097152 uart_divider=16)
"$sim" "+elf=$d/sw/mycpu/rv32i/quicksort.elf" +max-cycles=500000000 \
  "+stamp=$stamp" "+retire-log=$d/fixed.retire" > "$d/fixed.stdout"
echo "Harness exit code: $?"
grep '^pc=80000194 ' "$d/fixed.retire"
cmp "$d/fixed.stdout" software/programs/quicksort/expected.txt
```
