// SPDX-License-Identifier: MIT
// T4 Q3: read the number of taken loop branches and use it immediately.
#include <mmio.h>
#include <stdio.h>

#define INHIBIT_ALL 0x7fd
#define ZICSR_ON ".option push\n.option arch, +zicsr\n"
#define ZICSR_OFF ".option pop\n"

int main(void)
{
    unsigned sum, cycles, retired, taken, stalls, flushes, other;

    // Keep setup and reporting outside the counter window.
    __asm__ volatile(
        ZICSR_ON
        "csrw mcountinhibit, %[stop]\n"
        "csrwi mhpmevent3, %[branch]\n"
        "csrwi mhpmevent6, %[stall]\n"
        "csrwi mhpmevent7, %[flush]\n"
        "csrwi mhpmevent10, %[other]\n"
        "csrw mcycle, zero\n"
        "csrw minstret, zero\n"
        "csrw mhpmcounter3, zero\n"
        "csrw mhpmcounter6, zero\n"
        "csrw mhpmcounter7, zero\n"
        "csrw mhpmcounter10, zero\n"
        "li t0, 8\n"
        "li %[sum], 0\n"
        "csrw mcountinhibit, zero\n"
        "1:\n"
        "addi t0, t0, -1\n"
        "csrr t1, mhpmcounter3\n"
        "add %[sum], %[sum], t1\n"
        "bnez t0, 1b\n"
        "csrw mcountinhibit, %[stop]\n"
        "csrr %[cycles], mcycle\n"
        "csrr %[retired], minstret\n"
        "csrr %[taken], mhpmcounter3\n"
        "csrr %[stalls], mhpmcounter6\n"
        "csrr %[flushes], mhpmcounter7\n"
        "csrr %[others], mhpmcounter10\n"
        "csrw mcountinhibit, zero\n" ZICSR_OFF
        : [sum] "=&r"(sum), [cycles] "=r"(cycles), [retired] "=r"(retired),
          [taken] "=r"(taken), [stalls] "=r"(stalls), [flushes] "=r"(flushes),
          [others] "=r"(other)
        : [stop] "r"(INHIBIT_ALL), [branch] "i"(HPM_EVENT_TAKEN_BRANCH),
          [stall] "i"(HPM_EVENT_LOAD_USE_STALL),
          [flush] "i"(HPM_EVENT_FLUSH_BUBBLE), [other] "i"(HPM_EVENT_OTHER)
        : "t0", "t1", "memory");

    printf("csrloop: sum %u, taken %u\n", sum, taken);
    printf("perf: cycles %u, instret %u\n", cycles, retired);
    printf("perf: stalls %u, flushes %u, other %u\n", stalls, flushes, other);
    return sum != 28 || taken != 7;
}
