// SPDX-License-Identifier: MIT
// quiz-arith: write the routines of Problem C of the quiz here, in RV32I
// assembly. The contracts are in quiz-arith.h; the checks in main.c say what each
// routine must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// Every routine below returns zeros, so every check fails until you replace it.

    .text

    .globl quiz_mulu
    .type quiz_mulu, @function
quiz_mulu:                      # a0 = a * b modulo 2^32, a = a0, b = a1
    li      t0, 0
loop:
    andi    t1, a1, 1
    beq     t1, x0, skip_add
    add     t0, t0, a0
skip_add:
    slli    a0, a0, 1
    srli    a1, a1, 1
    bne     a1, x0, loop
    mv      a0, t0
    ret
    .size quiz_mulu, .-quiz_mulu

    .globl quiz_qmul15
    .type quiz_qmul15, @function
quiz_qmul15:                    # a0 = a * b in Q15, rounded, a tie away from zero
    addi    sp, sp, -16
    sw      ra, 12(sp)
    call    quiz_mulu
    lw      ra, 12(sp)
    addi    sp, sp, 16
    slt     t2, a0, zero
    beq     t2, zero, skip_neg
    neg     a0, a0
skip_neg:
    li      t0, 0x4000
    add     a0, a0, t0
    srli    a0, a0, 15
    beqz    t2, done
    neg     a0, a0
done:
    ret
    .size quiz_qmul15, .-quiz_qmul15

    .globl quiz_udivmod
    .type quiz_udivmod, @function
quiz_udivmod:                   # a0 = n / d, a1 = n % d (unsigned, d != 0)
    li   t0, 32
    li   t1, 0
div_loop:
    srli t2, a0, 31
    slli t1, t1, 1
    or   t1, t1, t2
    slli a0, a0, 1
    bltu t1, a1, div_skip
    sub  t1, t1, a1
    ori  a0, a0, 1
div_skip:
    addi t0, t0, -1
    bnez t0, div_loop
    mv   a1, t1
    ret
    .size quiz_udivmod, .-quiz_udivmod

    .globl quiz_isqrt
    .type quiz_isqrt, @function
quiz_isqrt:                     # a0 = floor(sqrt(x)), a1 = x - a0 * a0
    lui  t0, 0x40000
    li   t1, 0
isqrt_loop:
    .rept 4
    or   t2, t1, t0
    srli t1, t1, 1
    bltu a0, t2, 1f
    sub  a0, a0, t2
    or   t1, t1, t0
1:
    srli t0, t0, 2
    .endr
    bnez t0, isqrt_loop
    mv   a1, a0
    mv   a0, t1
    ret
    .size quiz_isqrt, .-quiz_isqrt

    .globl quiz_smin
    .type quiz_smin, @function
quiz_smin:                      # a0 = the smaller of a0 and a1 (signed)
    slt  t0, a0, a1
    neg  t0, t0
    xor  a0, a0, a1
    and  a0, a0, t0
    xor  a0, a0, a1
    ret
    .size quiz_smin, .-quiz_smin

    .globl quiz_clz5
    .type quiz_clz5, @function
quiz_clz5:                      # a0 = the leading zeros of a0 (a0 != 0)
    mv   t0, a0
    li   a0, 0
    srli t1, t0, 16
    bnez t1, clz5_check8
    addi a0, a0, 16
    slli t0, t0, 16
clz5_check8:
    srli t1, t0, 24
    bnez t1, clz5_check4
    addi a0, a0, 8
    slli t0, t0, 8
clz5_check4:
    srli t1, t0, 28
    bnez t1, clz5_check2
    addi a0, a0, 4
    slli t0, t0, 4
clz5_check2:
    srli t1, t0, 30
    bnez t1, clz5_check1
    addi a0, a0, 2
    slli t0, t0, 2
clz5_check1:
    bltz t0, clz5_done
    addi a0, a0, 1
clz5_done:
    ret
    .size quiz_clz5, .-quiz_clz5
