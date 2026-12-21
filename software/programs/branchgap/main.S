// SPDX-License-Identifier: MIT
// T4 Q2: alternate between a taken and an untaken branch after two nops.

    .text
    .globl main
    .type main, @function
main:
    addi    sp, sp, -16
    sw      ra, 12(sp)
    li      t1, 0
    li      t0, 8               // iterations left
    li      t2, 0               // fall-throughs
    li      t3, 0               // iterations done
loop:
    add     a1, t1, t1
    nop
    nop
    beq     a1, zero, n
    addi    t2, t2, 1
n:
    addi    t3, t3, 1
    xori    t1, t1, 1
    addi    t0, t0, -1
    bne     t0, zero, loop

    li      a1, 8
    bne     t3, a1, fail
    li      a1, 4
    bne     t2, a1, fail
    la      a0, ok
    call    puts
    li      a0, 0
    j       done
fail:
    la      a0, bad
    call    puts
    li      a0, 1
done:
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret
    .size main, . - main

    .section .rodata
ok:
    .string "branchgap: 8 iterations, 4 fall-throughs"
bad:
    .string "branchgap: wrong count"
