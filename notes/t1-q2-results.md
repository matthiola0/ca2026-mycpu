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

The problem starts in `software/runtime/link.ld`. It calculates
`__stack_top` by adding the RAM size to the base address. With
`LENGTH = 4M`, the startup code sets `sp` to `0x80400000`. The 2 MiB
RAM ends at `0x801FFFFF`. Setting `sp` doesn't access memory, so the
CPU reaches `main` before the first stack store fails.

No device handles `0x803FFFF4`, so `DataBus` immediately returns a
valid response with the error bit set. `MemoryAccess` raises `fault`,
and the CPU halts with cause 5 (`BadAddress`). The simulator adds 64
to the halt cause, giving **64 + 5 = 69**. That explains the
`Error 69` in the output from `make sim`. The exit code of `make` itself was 2.

## Fix and verification

I changed `LENGTH` from `4M` to `2M` in a copy of `link.ld` and rebuilt
`quicksort`. I ran it on the same 2 MiB CPU model without changing the RTL.

The stack now started at `0x80200000`. After `main` reserved 32 bytes,
`sp` was `0x801FFFE0`. This time the log shows the four-byte write at
`0x801FFFF4`, and the PC advanced to `0x80000198`.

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
make -C software quicksort ARCH=rv32i
make -C 1-single-cycle sim RAM_BYTES=2097152 \
  ELF=../build/sw/mycpu/rv32i/quicksort.elf SIM_ARGS=+retire-log=../build/q2.log
tail -4 build/q2.log

sed 's/LENGTH = 4M/LENGTH = 2M/' software/runtime/link.ld > build/link-2m.ld
make -C software quicksort ARCH=rv32i BUILD=../build/q2-fixed \
  LDFLAGS="-march=rv32i -mabi=ilp32 -nostdlib -static -T ../build/link-2m.ld -Wl,--no-warn-rwx-segments"
make -C 1-single-cycle sim RAM_BYTES=2097152 \
  ELF=../build/q2-fixed/sw/mycpu/rv32i/quicksort.elf \
  SIM_ARGS=+retire-log=../build/q2-fixed.log
grep '^pc=80000194 ' build/q2-fixed.log
cat software/programs/quicksort/expected.txt
```
