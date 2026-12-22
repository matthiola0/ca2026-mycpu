# T5 Q2 — Wait states

I measured **3.646 CPI** for `qrcode-table-L` on `Forward`, up from
1.819. I underestimated the cost by **2,695 cycles** in my
[prediction](t5-q2.md) in `6b770d7`. The QR output still matched
`expected.txt`.

| Level L | Measured at 0 | Predicted at 2 | Measured at 2 |
| --- | ---: | ---: | ---: |
| Cycles | 1,145,968 | 2,294,957 | 2,297,652 |
| Instructions retired | 630,122 | 630,122 | 630,122 |
| CPI | 1.819 | 3.642 | 3.646 |

## Where the extra 2,695 cycles came from

I reconstructed fetch requests between the two `rdcycle` reads
(cycles 23,270 to 2,320,922). I tracked queue occupancy from
`fetch.valid`, `decode.stall` and `fetch.flush`. I allowed a new
request when a slot was free and the previous read had returned
or was returning that cycle. I checked the responses against
`fetch.valid` after dropping wrong-path words.

I counted 743,291 requests, 897 more than the 742,394 I expected.
I split the log at each redirect and compared the request count
with my allowance for useful words and wrong-path fetches.

| Where I missed requests | Extra fetches |
| --- | ---: |
| Branch three instructions after a divide or remainder | 440 |
| Branch four instructions after a divide or remainder | 348 |
| Divide followed by a store and a branch | 2 |
| Load, store, one intervening instruction, then a branch | 105 |
| Return after the final run of loads | 2 |

I allowed 25 extra cycles per divide for the full queue. I missed
the words already queued past a nearby branch when EX resumed.
Consecutive data accesses also delayed some redirects long enough
for fetch to request more words on the old path.

I found 2,711 gaps of 28 cycles between requests, exactly the
`3 + 25` I expected. Four gaps near the loads at the end of
`qr_encode` lasted four cycles each instead of three. The queue
had no free slot when the next request was due.

```text
Extra cycles   897 × 3 + 4 = 2,695
Measured CPI   (2,294,957 + 2,695) / 630,122 = 3.646
```

## Checking the HPM region

| Counter | RAM_WAIT=0 | RAM_WAIT=2 | Change |
| --- | ---: | ---: | ---: |
| hpm_cycles | 1,145,992 | 2,297,682 | +1,151,690 |
| hpm_instret | 630,138 | 630,138 | 0 |
| Event 1 — Divider busy | 92,174 | 92,174 | 0 |
| Event 2 — Taken branch or jump | 83,410 | 83,410 | 0 |
| Event 3 — Trap taken | 0 | 0 | 0 |
| Event 4 — Load-use stall | 43,334 | 43,334 | 0 |
| Event 5 — Flush bubble | 166,820 | 166,820 | 0 |
| Event 6 — Instruction-side wait | 83,410 | 974,970 | +891,560 |
| Event 7 — Data-side wait | 130,082 | 390,246 | +260,164 |
| Event 8 — Other | 34 | 0 | −34 |

I saw the same 2,711 divisions and remainders at 34 cycles each,
the same load-use count and no traps. Each redirect still flushed
two slots. With one instruction every three cycles, fetch also
left ID empty on straight-line code. Those gaps covered the CSR
waits around the encoder, leaving no cycles in event 8.

Each of the 96,262 loads and 33,820 stores cost two more waits,
so event 7 matched my prediction. I get
`891,560 + 260,164 − 34 = 1,151,690` extra HPM cycles.
The markers covered 24 cycles outside the timed interval at zero
waits and 30 at two waits. That accounts for the six-cycle
difference from the timed increase of 1,151,684.

## Following one load through both RAM ports

![Instruction and data reads with AR and R handshakes three cycles apart](images/t5-q2/reads.png)

I counted a transfer when VALID and READY were both high.
The instruction port accepted `0x800000f8` in cycle 23,285.
After cycles 23,286 and 23,287, it returned `0x00412603`
(`lw a2,4(sp)`) in cycle 23,288 and accepted the next address.

The load issued AR for `0x803fff74` in cycle 23,291. I saw
`io_d_r_ready` high and `io_d_r_valid` low in cycles 23,292
and 23,293. Both were high in cycle 23,294 and the load read zero.

## Experiment Commands

```sh
cd 5-soc
mkdir -p ../build/t5q2-w2
make sim RAM_WAIT=2 ARCH=rv32im_zicsr VARIANT=Forward \
  ELF=../build/sw/mycpu/rv32im_zicsr/qrcode.elf \
  SIM_ARGS="+retire-log=../build/t5q2-w2/L.retire \
    +obs-trace=../build/t5q2-w2/L.obs +obs-task=T5 \
    +obs-variant=Forward +obs-cycles=2500000"
```

I capped a second run at cycle 23,320 to capture just the waveform.
The simulator reported timeout 124 at that limit. The full run
above exited with code 0.

```sh
make sim RAM_WAIT=2 ARCH=rv32im_zicsr VARIANT=Forward MAX_CYCLES=23320 \
  ELF=../build/sw/mycpu/rv32im_zicsr/qrcode.elf \
  SIM_ARGS="+trace=../build/t5q2-w2/reads.fst +trace-start=23270"
```
