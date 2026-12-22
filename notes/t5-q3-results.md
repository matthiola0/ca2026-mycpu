# T5 Q3 — A device access

I measured **2 cycles per RAM store** and **3 per VGA store** on
`Forward` with `RAM_WAIT=0`. Both matched my [prediction](t5-q3.md)
in `319015e`. I read back `0x2468ac` from both destinations.

| Destination | First rdcycle | Last rdcycle | Predicted cycles | Measured cycles | Cycles per store including overhead |
| --- | ---: | ---: | ---: | ---: | ---: |
| RAM | 94 | 264 | 170 | 170 | 2.65625 |
| VGA palette | 284 | 518 | 234 | 234 | 3.65625 |

## Counting the stores

I counted 64 stores to `0x80001d94` and 64 to `0x20000040` between
the two reads in each call. I excluded the write that restored
the original color after the second loop.

The first RAM store sent its address and data in cycle 97 and
retired with the B response in cycle 98. I saw the same two-cycle
sequence for all 64 RAM stores. Each VGA store took one cycle
longer, accounting for the full 64-cycle difference.

I subtracted 16 loop instructions, 21 cycles for seven taken
branches and five cycles for the counter reads.

```text
RAM   (264 − 94  − 42) / 64 = 2 cycles per store
VGA   (518 − 284 − 42) / 64 = 3 cycles per store
```

## Following the first VGA store

I checked all 64 writes at the AXI port of `TOP.SimTop.shell_3`.
Each followed the same pattern. The pairs below show `VALID/READY`.

| Cycle | AW | W | B | Transfer |
| --- | --- | --- | --- | --- |
| 287 | 1/1 | 1/1 | 0/0 | Address and data |
| 288 | 0/0 | 0/0 | 0/1 | VGA request and response |
| 289 | 0/1 | 0/1 | 1/1 | Write response |

![VGA shell signals for the first two palette writes](images/t5-q3/vga-store.png)

In cycle 287, the crossbar routed `0x20000040` and `0x002468ac`
to the VGA shell together. I saw BREADY low at the shell because
the crossbar had yet to register the destination.

In cycle 288, both queues were full. I saw `io_device_req_valid`,
`io_device_req_ready` and `io_device_resp_valid` high together.
VGA accepted the write once. The crossbar now passed BREADY
through, but `MemPortSlave` registered the reply, delaying BVALID
by one cycle.

In cycle 289, BVALID and BREADY were both high. The store retired.
AWREADY and WREADY were high again, but neither channel had a
valid request until cycle 290.

## Experiment Commands

```sh
cd 5-soc
make -C ../software storecost ARCH=rv32im_zicsr
mkdir -p ../build/t5q3
make sim VARIANT=Forward ARCH=rv32im_zicsr RAM_WAIT=0 \
  ELF=../build/sw/mycpu/rv32im_zicsr/storecost.elf \
  SIM_ARGS="+retire-log=../build/t5q3/store.retire +trace=../build/t5q3/store.fst"
```
