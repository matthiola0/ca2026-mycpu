// SPDX-License-Identifier: MIT
// quiz-nn: write the routines of Problem E of the quiz here, in RV32I assembly.
// The contracts are in quiz-nn.h; the checks in main.c say what each routine
// must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// quiz_states (the array of states) is defined by main.c: use
// lui/addi with %hi(quiz_states) and %lo(quiz_states). The tables of the network
// come in through the pointer in a1 of quiz_net.
// Every routine below returns zeros, so every check fails until you replace it.

    .text

    .globl quiz_rank
    .type quiz_rank, @function
quiz_rank:                      # a0 = p * 1197 + o, p = a0, o = a1
    slli t0, a0, 2
    add  t0, t0, a0
    slli t1, a0, 7
    add  t0, t0, t1
    slli t1, t0, 3
    add  t0, t0, t1
    add  a0, t0, a1
    ret
    .size quiz_rank, .-quiz_rank

    .globl quiz_slot
    .type quiz_slot, @function
quiz_slot:                      # a0 = quiz_states + 130 * i, i = a0
    slli t0, a0, 7
    slli a0, a0, 1
    add  a0, a0, t0
    lui  t1, %hi(quiz_states)
    addi t1, t1, %lo(quiz_states)
    add  a0, a0, t1
    ret
    .size quiz_slot, .-quiz_slot

    .globl quiz_state_copy
    .type quiz_state_copy, @function
quiz_state_copy:                # element dst = element src, dst = a0, src = a1 (even)
    lui  t0, %hi(quiz_states)
    addi t0, t0, %lo(quiz_states)
    slli t1, a0, 7
    slli a0, a0, 1
    add  a0, a0, t1
    add  a0, a0, t0
    slli t1, a1, 7
    slli a1, a1, 1
    add  a1, a1, t1
    add  a1, a1, t0
    .irp off, 0, 16, 32, 48, 64, 80, 96, 112
    lw   t0, \off+0(a1)
    lw   t1, \off+4(a1)
    lw   t2, \off+8(a1)
    lw   t3, \off+12(a1)
    sw   t0, \off+0(a0)
    sw   t1, \off+4(a0)
    sw   t2, \off+8(a0)
    sw   t3, \off+12(a0)
    .endr
    lhu  t0, 128(a1)
    sh   t0, 128(a0)
    ret
    .size quiz_state_copy, .-quiz_state_copy

    .globl quiz_mul16
    .type quiz_mul16, @function
quiz_mul16:                     # a0 = a * b, a = a0, b = a1 from -4096 to 4096
    bgez a1, mul16_start
    neg  a0, a0
    neg  a1, a1
mul16_start:
    li   t0, 0
mul16_loop:
    andi t1, a1, 1
    beqz t1, mul16_bit1
    add  t0, t0, a0
mul16_bit1:
    andi t1, a1, 2
    beqz t1, mul16_bit2
    slli t2, a0, 1
    add  t0, t0, t2
mul16_bit2:
    andi t1, a1, 4
    beqz t1, mul16_bit3
    slli t2, a0, 2
    add  t0, t0, t2
mul16_bit3:
    andi t1, a1, 8
    beqz t1, mul16_next
    slli t2, a0, 3
    add  t0, t0, t2
mul16_next:
    slli a0, a0, 4
    srli a1, a1, 4
    bnez a1, mul16_loop
    mv   a0, t0
    ret
    .size quiz_mul16, .-quiz_mul16

    .globl quiz_net
    .type quiz_net, @function
quiz_net:                       # a0 = the sine of u in Q4.12, u = a0, tables at a1
    addi sp, sp, -32
    sw   ra, 28(sp)
    sw   s0, 24(sp)
    sw   s1, 20(sp)
    sw   s2, 16(sp)
    sw   s3, 12(sp)
    sw   s4, 8(sp)
    sw   s5, 4(sp)
    mv   s0, a1
    mv   s1, a0
    lh   s2, 48(a1)
    slli s2, s2, 12
    addi s3, a1, 50
    addi s4, a1, 16
net_loop:
    lh   a0, 0(s0)
    mv   a1, s1
    call quiz_mul16
    srai a0, a0, 12
    lh   t0, 16(s0)
    add  a0, a0, t0
    li   t0, 16384
    add  a0, a0, t0
    bgez a0, net_low_ok
    li   a0, 0
net_low_ok:
    li   t0, 32767
    bge  t0, a0, net_high_ok
    mv   a0, t0
net_high_ok:
    srli t0, a0, 10
    andi a1, a0, 1023
    slli t0, t0, 1
    add  t0, s3, t0
    lh   s5, 0(t0)
    lh   a0, 2(t0)
    sub  a0, a0, s5
    call quiz_mul16
    srai a0, a0, 10
    add  a1, a0, s5
    lh   a0, 32(s0)
    call quiz_mul16
    add  s2, s2, a0
    addi s0, s0, 2
    bne  s0, s4, net_loop
    srai a0, s2, 12
    lw   ra, 28(sp)
    lw   s0, 24(sp)
    lw   s1, 20(sp)
    lw   s2, 16(sp)
    lw   s3, 12(sp)
    lw   s4, 8(sp)
    lw   s5, 4(sp)
    addi sp, sp, 32
    ret
    .size quiz_net, .-quiz_net

    .globl quiz_dfs
    .type quiz_dfs, @function
quiz_dfs:                       # a0 = sum over m = n..0 of (x ^ m), n = a0, x = a1
    beqz a0, dfs_base
    addi sp, sp, -16
    sw   ra, 12(sp)
    xor  t0, a1, a0
    sw   t0, 8(sp)
    addi a0, a0, -1
    jal  ra, quiz_dfs
    lw   t0, 8(sp)
    lw   ra, 12(sp)
    addi sp, sp, 16
    add  a0, a0, t0
    ret
dfs_base:
    mv   a0, a1
    ret
    .size quiz_dfs, .-quiz_dfs
