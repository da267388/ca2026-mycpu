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
bltu    a0, a1, .Lmulu_swap # keep smaller operand as multiplier (a1 <= a0 falls through)
    # Peeled first 4 bits (a1 = multiplier, a0 = multiplicand), 0-stall on Stall
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t2, t0, a0          # acc1 = bit0 * a0
    and     t6, t1, t4          # acc2 = bit1 * (a0 << 1)
    slli    a2, a1, 28
    and     t3, t3, t5          # p2
    slli    t4, a0, 3
    srai    a2, a2, 31
    srli    a1, a1, 4
    slli    a0, a0, 4
    and     a2, a2, t4          # p3
    add     t2, t2, t3          # acc1 += p2
    beqz    a1, .Lmulu_peel_done
    add     t6, t6, a2          # acc2 += p3
.Lmulu_loop:                    # 4-bit branchless dual-accumulator loop (0 Stall bubbles)
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t0, t0, a0
    slli    a2, a1, 28
    and     t1, t1, t4
    slli    t4, a0, 3
    srai    a2, a2, 31
    and     t3, t3, t5
    add     t2, t2, t0
    and     a2, a2, t4
    add     t6, t6, t1
    srli    a1, a1, 4
    add     t2, t2, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    bnez    a1, .Lmulu_loop
.Lmulu_done:
    add     a0, t2, t6
    ret
.Lmulu_peel_done:
    add     t6, t6, a2
    add     a0, t2, t6
    ret
.Lmulu_swap:
    mv      t0, a0
    mv      a0, a1
    mv      a1, t0
    li      t2, 0
    li      t6, 0
    bnez    a1, .Lmulu_loop
    li      a0, 0
    ret
    .size quiz_mulu, .-quiz_mulu

    .globl quiz_qmul15
    .type quiz_qmul15, @function
quiz_qmul15:                    # a0 = a * b in Q15, rounded, a tie away from zero
    xor     a4, a0, a1          # result sign bit in bit 31
    srai    t0, a0, 31          # sign mask of a0
    srai    t1, a1, 31          # sign mask of a1
    srai    a4, a4, 31          # a4 = result sign mask (0 or -1)
    xor     a0, a0, t0
    xor     a1, a1, t1
    sub     a0, a0, t0          # |a0| (0..32768)
    sub     a1, a1, t1          # |a1| (0..32768)
    lui     t2, 4               # t2 = 0x4000 (rounding bias, fills Stall slot before bltu)
    bltu    a0, a1, .Lqmul_swap
    # |a1| <= |a0|: peeled first 4 bits with a1 as multiplier
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t0, t0, a0
    slli    a2, a1, 28
    and     t6, t1, t4
    slli    t4, a0, 3
    srai    a2, a2, 31
    and     t3, t3, t5
    add     t2, t2, t0
    and     a2, a2, t4
    srli    a1, a1, 4
    add     t2, t2, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    bnez    a1, .Lqmul_loop
    add     a0, t2, t6
    srli    a0, a0, 15
    bgez    a4, .Lqmul_ret0
    sub     a0, zero, a0
.Lqmul_ret0:
    ret
.Lqmul_swap:
    # |a0| < |a1|: peeled first 4 bits with a0 as multiplier
    slli    t0, a0, 31
    slli    t1, a0, 30
    slli    t3, a0, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a1, 1
    slli    t5, a1, 2
    and     t0, t0, a1
    slli    a2, a0, 28
    and     t6, t1, t4
    slli    t4, a1, 3
    srai    a2, a2, 31
    and     t3, t3, t5
    add     t2, t2, t0
    and     a2, a2, t4
    mv      a3, a1
    add     t2, t2, t3
    srli    a1, a0, 4
    add     t6, t6, a2
    slli    a0, a3, 4
    beqz    a1, .Lqmul_done
.Lqmul_loop:                    # 4-bit branchless dual-accumulator loop (0 Stall bubbles)
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t0, t0, a0
    slli    a2, a1, 28
    and     t1, t1, t4
    slli    t4, a0, 3
    srai    a2, a2, 31
    and     t3, t3, t5
    add     t2, t2, t0
    and     a2, a2, t4
    add     t6, t6, t1
    srli    a1, a1, 4
    add     t2, t2, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    bnez    a1, .Lqmul_loop
.Lqmul_done:
    add     a0, t2, t6
    srli    a0, a0, 15
    bgez    a4, .Lqmul_ret1
    sub     a0, zero, a0
.Lqmul_ret1:
    ret
    .size quiz_qmul15, .-quiz_qmul15

    .globl quiz_udivmod
    .type quiz_udivmod, @function
quiz_udivmod:                   # a0 = n / d, a1 = n % d (unsigned, d != 0)
    bltu    a0, a1, .Ludiv_zero
    mv      t1, a0              # t1 = r = n (constant during alignment)
    srli    t3, a0, 16          # preshift n >> 16, 8, 4 (eliminates alignment stalls)
    srli    t5, a0, 8
    srli    t6, a0, 4
    li      t2, 0               # t2 = shift * 20 (byte offset into 31-step ladder)
    bltu    t3, a1, .Ludiv_al8
    slli    a1, a1, 16
    addi    t2, t2, 320
.Ludiv_al8:
    srli    a2, t1, 2           # preshift n >> 2, 1 (fills Stall slots)
    srli    a3, t1, 1
    bltu    t5, a1, .Ludiv_al4
    slli    a1, a1, 8
    addi    t2, t2, 160
.Ludiv_al4:
    bltu    t6, a1, .Ludiv_al2
    slli    a1, a1, 4
    addi    t2, t2, 80
.Ludiv_al2:
    bltu    a2, a1, .Ludiv_al1
    slli    a1, a1, 2
    addi    t2, t2, 40
.Ludiv_al1:
    bltu    a3, a1, .Ludiv_go
    slli    a1, a1, 1
    addi    t2, t2, 20
.Ludiv_go:
    .option push
    .option norelax
.Ludiv_base:
    auipc   t4, %pcrel_hi(.Ludiv_end)
    sub     t1, t1, a1
    srli    a1, a1, 1
    addi    t4, t4, %pcrel_lo(.Ludiv_base)
    addi    a0, zero, 1
    mv      t0, a1
    sub     t4, t4, t2
    jr      t4
    # 31 unrolled ping-pong restoring steps (strictly 5 insts = 20 bytes per step)
.Ludiv_s31:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s30
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s30:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s29
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s29:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s28
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s28:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s27
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s27:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s26
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s26:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s25
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s25:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s24
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s24:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s23
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s23:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s22
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s22:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s21
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s21:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s20
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s20:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s19
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s19:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s18
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s18:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s17
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s17:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s16
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s16:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s15
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s15:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s14
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s14:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s13
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s13:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s12
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s12:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s11
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s11:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s10
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s10:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s9
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s9:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s8
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s8:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s7
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s7:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s6
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s6:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s5
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s5:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s4
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s4:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s3
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s3:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_s2
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_s2:
    srli    t0, a1, 1
    slli    a0, a0, 1
    bltu    t1, a1, .Ludiv_s1
    sub     t1, t1, a1
    addi    a0, a0, 1
.Ludiv_s1:
    srli    a1, t0, 1
    slli    a0, a0, 1
    bltu    t1, t0, .Ludiv_end
    sub     t1, t1, t0
    addi    a0, a0, 1
.Ludiv_end:
    .option pop
    mv      a1, t1
    ret
.Ludiv_zero:
    mv      a1, a0
    li      a0, 0
    ret
    .size quiz_udivmod, .-quiz_udivmod

    .globl quiz_isqrt
    .type quiz_isqrt, @function
quiz_isqrt:                     # a0 = floor(sqrt(x)), a1 = x - a0 * a0
    mv      a1, a0              # a1 = rem = x
    srli    t0, a0, 16
    srli    t1, a0, 8           # fall-through preshift (eliminates EB/Stall bubbles)
    bnez    t0, .Liq_hi16
    srli    t2, a1, 4
    bnez    t1, .Liq_b8_15
    srli    t3, a1, 2
    bnez    t2, .Liq_b4_7
    bnez    t3, .Liq_init1
    beqz    a1, .Liq_ret0
    li      a0, 1
    addi    a1, a1, -1
    ret
.Liq_ret0:
    li      a0, 0
    ret
.Liq_init1:
    li      a0, 4
    addi    a1, a1, -4
    j       .Liq_s0
.Liq_b4_7:
    srli    t3, t2, 2
    bnez    t3, .Liq_init3
    li      a0, 16
    addi    a1, a1, -16
    j       .Liq_s1
.Liq_init3:
    li      a0, 64
    addi    a1, a1, -64
    j       .Liq_s2
.Liq_b8_15:
    srli    t2, t1, 4
    srli    t3, t1, 2
    bnez    t2, .Liq_b12_15
    bnez    t3, .Liq_init5
    li      a0, 256
    addi    a1, a1, -256
    j       .Liq_s3
.Liq_init5:
    li      a0, 1024
    addi    a1, a1, -1024
    j       .Liq_s4
.Liq_b12_15:
    srli    t3, t2, 2
    bnez    t3, .Liq_init7
    lui     a0, 0x1             # 1 << 12
    sub     a1, a1, a0
    j       .Liq_s5
.Liq_init7:
    lui     a0, 0x4             # 1 << 14
    lui     t1, 0x1             # next bit = 1 << 12
    sub     a1, a1, a0
    j       .Liq_s6
.Liq_hi16:
    srli    t1, t0, 8
    srli    t2, t0, 4
    bnez    t1, .Liq_b24_31
    srli    t3, t0, 2
    bnez    t2, .Liq_b20_23
    bnez    t3, .Liq_init9
    lui     a0, 0x10            # 1 << 16
    lui     t2, 0x4             # next bit = 1 << 14
    sub     a1, a1, a0
    j       .Liq_s7
.Liq_init9:
    lui     a0, 0x40            # 1 << 18
    lui     t1, 0x10            # next bit = 1 << 16
    sub     a1, a1, a0
    j       .Liq_s8
.Liq_b20_23:
    srli    t3, t2, 2
    bnez    t3, .Liq_init11
    lui     a0, 0x100           # 1 << 20
    lui     t2, 0x40            # next bit = 1 << 18
    sub     a1, a1, a0
    j       .Liq_s9
.Liq_init11:
    lui     a0, 0x400           # 1 << 22
    lui     t1, 0x100           # next bit = 1 << 20
    sub     a1, a1, a0
    j       .Liq_s10
.Liq_b24_31:
    srli    t2, t1, 4
    srli    t3, t1, 2
    bnez    t2, .Liq_b28_31
    bnez    t3, .Liq_init13
    lui     a0, 0x1000          # 1 << 24
    lui     t2, 0x400           # next bit = 1 << 22
    sub     a1, a1, a0
    j       .Liq_s11
.Liq_init13:
    lui     a0, 0x4000          # 1 << 26
    lui     t1, 0x1000          # next bit = 1 << 24
    sub     a1, a1, a0
    j       .Liq_s12
.Liq_b28_31:
    srli    t3, t2, 2
    bnez    t3, .Liq_init15
    lui     a0, 0x10000         # 1 << 28
    lui     t2, 0x4000          # next bit = 1 << 26
    sub     a1, a1, a0
    j       .Liq_s13
.Liq_init15:
    lui     a0, 0x40000         # 1 << 30
    lui     t1, 0x10000         # next bit = 1 << 28
    sub     a1, a1, a0
    # 15 unrolled restoring isqrt steps (s14..s6 ping-pong t1/t2; s5..s0 immediate bit)
.Liq_s14:
    srli    t2, t1, 2
    add     t0, a0, t1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s13
    add     a0, a0, t1
    sub     a1, a1, t0
.Liq_s13:
    srli    t1, t2, 2
    add     t0, a0, t2
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s12
    add     a0, a0, t2
    sub     a1, a1, t0
.Liq_s12:
    srli    t2, t1, 2
    add     t0, a0, t1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s11
    add     a0, a0, t1
    sub     a1, a1, t0
.Liq_s11:
    srli    t1, t2, 2
    add     t0, a0, t2
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s10
    add     a0, a0, t2
    sub     a1, a1, t0
.Liq_s10:
    srli    t2, t1, 2
    add     t0, a0, t1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s9
    add     a0, a0, t1
    sub     a1, a1, t0
.Liq_s9:
    srli    t1, t2, 2
    add     t0, a0, t2
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s8
    add     a0, a0, t2
    sub     a1, a1, t0
.Liq_s8:
    srli    t2, t1, 2
    add     t0, a0, t1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s7
    add     a0, a0, t1
    sub     a1, a1, t0
.Liq_s7:
    srli    t1, t2, 2
    add     t0, a0, t2
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s6
    add     a0, a0, t2
    sub     a1, a1, t0
.Liq_s6:
    add     t0, a0, t1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s5
    add     a0, a0, t1
    sub     a1, a1, t0
.Liq_s5:
    addi    t0, a0, 1024
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s4
    addi    a0, a0, 1024
    sub     a1, a1, t0
.Liq_s4:
    addi    t0, a0, 256
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s3
    addi    a0, a0, 256
    sub     a1, a1, t0
.Liq_s3:
    addi    t0, a0, 64
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s2
    addi    a0, a0, 64
    sub     a1, a1, t0
.Liq_s2:
    addi    t0, a0, 16
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s1
    addi    a0, a0, 16
    sub     a1, a1, t0
.Liq_s1:
    addi    t0, a0, 4
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_s0
    addi    a0, a0, 4
    sub     a1, a1, t0
.Liq_s0:
    addi    t0, a0, 1
    srli    a0, a0, 1
    bltu    a1, t0, .Liq_done
    addi    a0, a0, 1
    sub     a1, a1, t0
.Liq_done:
    ret
    .size quiz_isqrt, .-quiz_isqrt

    .globl quiz_smin
    .type quiz_smin, @function
quiz_smin:                      # a0 = the smaller of a0 and a1 (signed)
    blt     a0, a1, .Lsmin_done # 0 stall on all 6 models; beats branchless by >2x
    mv      a0, a1
.Lsmin_done:
    ret
    .size quiz_smin, .-quiz_smin

    .globl quiz_clz5
    .type quiz_clz5, @function
quiz_clz5:                      # a0 = the leading zeros of a0 (a0 != 0)
    # 4-level binary decision tree (16 leaves, fall-through preshifted for 0 EB stall)
    srli    t0, a0, 16
    srli    t1, a0, 8
    bnez    t0, .Lclz_h16
    srli    t2, a0, 4
    bnez    t1, .Lclz_b8_15
    srli    t3, a0, 2
    bnez    t2, .Lclz_b4_7
    sltiu   t4, a0, 2
    bnez    t3, .Lclz_p2
    addi    a0, t4, 30
    ret
.Lclz_p2:
    sltiu   a0, t3, 2
    addi    a0, a0, 28
    ret
.Lclz_b4_7:
    srli    t3, t2, 2
    sltiu   t4, t2, 2
    bnez    t3, .Lclz_p6
    addi    a0, t4, 26
    ret
.Lclz_p6:
    sltiu   a0, t3, 2
    addi    a0, a0, 24
    ret
.Lclz_b8_15:
    srli    t2, t1, 4
    srli    t3, t1, 2
    bnez    t2, .Lclz_b12_15
    sltiu   t4, t1, 2
    bnez    t3, .Lclz_p10
    addi    a0, t4, 22
    ret
.Lclz_p10:
    sltiu   a0, t3, 2
    addi    a0, a0, 20
    ret
.Lclz_b12_15:
    srli    t3, t2, 2
    sltiu   t4, t2, 2
    bnez    t3, .Lclz_p14
    addi    a0, t4, 18
    ret
.Lclz_p14:
    sltiu   a0, t3, 2
    addi    a0, a0, 16
    ret
.Lclz_h16:
    srli    t1, t0, 8
    srli    t2, t0, 4
    bnez    t1, .Lclz_b24_31
    srli    t3, t0, 2
    bnez    t2, .Lclz_b20_23
    sltiu   t4, t0, 2
    bnez    t3, .Lclz_p18
    addi    a0, t4, 14
    ret
.Lclz_p18:
    sltiu   a0, t3, 2
    addi    a0, a0, 12
    ret
.Lclz_b20_23:
    srli    t3, t2, 2
    sltiu   t4, t2, 2
    bnez    t3, .Lclz_p22
    addi    a0, t4, 10
    ret
.Lclz_p22:
    sltiu   a0, t3, 2
    addi    a0, a0, 8
    ret
.Lclz_b24_31:
    srli    t2, t1, 4
    srli    t3, t1, 2
    bnez    t2, .Lclz_b28_31
    sltiu   t4, t1, 2
    bnez    t3, .Lclz_p26
    addi    a0, t4, 6
    ret
.Lclz_p26:
    sltiu   a0, t3, 2
    addi    a0, a0, 4
    ret
.Lclz_b28_31:
    srli    t3, t2, 2
    sltiu   t4, t2, 2
    bnez    t3, .Lclz_p30
    addi    a0, t4, 2
    ret
.Lclz_p30:
    sltiu   a0, t3, 2
    ret
    .size quiz_clz5, .-quiz_clz5
