// SPDX-License-Identifier: MIT
// T5 Q3: run the same store loop against RAM and VGA palette entry 0.
#include <mmio.h>
#include <stdio.h>

static volatile uint32_t ram_word;

static __attribute__((noinline, noipa)) uint32_t
store_cycles(volatile uint32_t *dest, uint32_t value)
{
    uint32_t start, end;

    // Eight passes of eight stores. Keep the loop and both reads together.
    __asm__ volatile(
        ".option push\n"
        ".option arch, +zicsr\n"
        "li t0, 8\n"
        "rdcycle %[start]\n"
        "1:\n"
        ".rept 8\n"
        "sw %[value], 0(%[dest])\n"
        ".endr\n"
        "addi t0, t0, -1\n"
        "bnez t0, 1b\n"
        "rdcycle %[end]\n"
        ".option pop\n"
        : [start] "=&r"(start), [end] "=r"(end)
        : [dest] "r"(dest), [value] "r"(value)
        : "t0", "memory");
    return end - start;
}

int main(void)
{
    volatile uint32_t *palette = (volatile uint32_t *) (VGA_BASE + VGA_PALETTE);
    const uint32_t color = 0x2468ac;
    uint32_t saved = *palette;
    uint32_t ram = store_cycles(&ram_word, color);
    uint32_t vga = store_cycles(palette, color);
    uint32_t readback = *palette;
    *palette = saved;

    printf("perf: RAM cycles %u, VGA cycles %u\n", (unsigned) ram,
           (unsigned) vga);
    if (ram_word != color || readback != color)
        return 1;
    puts("storecost: RAM and VGA readback passed");
    return 0;
}
