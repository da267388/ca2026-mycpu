// SPDX-License-Identifier: MIT
// quiz-sine: write the routines of Problem D of the quiz here, in RV32I
// assembly. The contracts are in quiz-sine.h; the checks in main.c say what each
// routine must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// The harness gives no table: the coefficients A, B and C of quiz_sinq are yours
// to derive and to place (quiz-sine.h says how), and so is Q = 1024.
// Every routine below returns zeros, so every check fails until you replace it.

    .text

    .globl quiz_f32_to_bf16
    .type quiz_f32_to_bf16, @function
quiz_f32_to_bf16:               # a0 = the BF16 pattern of the binary32 pattern a0 (no NaN)
    lui     t1, 8               # t1 = 0x8000
    srli    t0, a0, 16          # t0 = kept
    addi    t1, t1, -1          # t1 = 0x7FFF
    andi    t0, t0, 1           # t0 = kept & 1 (tie-to-even bit)
    add     a0, a0, t1          # a0 = u + 0x7FFF
    add     a0, a0, t0          # a0 = u + 0x7FFF + (kept & 1)
    srli    a0, a0, 16          # drop low 16 bits
    ret
    .size quiz_f32_to_bf16, .-quiz_f32_to_bf16

    .globl quiz_fold
    .type quiz_fold, @function
quiz_fold:                      # a0 = r (0 to Q), a1 = 1 when the sine of the angle a0 is negative
    andi    t0, a0, 0x400       # bit 10: 1 iff p = (angle & 0x7FF) >= 1024
    srli    a1, a0, 11          # bit 0 = angle[11] (half-turn sign)
    sub     t1, zero, a0        # speculative -angle (fills Stall slot before branch)
    bnez    t0, .Lfold_mirror   # dist(t0)=3: 0 stall on Stall & EarlyBranch
    andi    a1, a1, 1           # dist(a1)=3: 0 stall
    andi    a0, a0, 0x7ff       # r = p (0..1023)
    ret
.Lfold_mirror:
    andi    a1, a1, 1           # 0 stall
    andi    a0, t1, 0x7ff       # r = (-angle) & 0x7FF = 2048 - p (1..1024)
    ret
    .size quiz_fold, .-quiz_fold

    .globl quiz_mulq15
    .type quiz_mulq15, @function
quiz_mulq15:                    # a0 = (a0 * a1) >> 15, unsigned, the product below 2^32
    bltu    a1, a0, .Lmulq_swap # keep smaller operand as multiplier (a0 <= a1 falls through)
    # Peeled first 2 bits with a0 as multiplier, a1 as multiplicand (dual acc: t2, t6)
    slli    t0, a0, 31
    slli    t1, a0, 30
    slli    t3, a1, 1
    srai    t0, t0, 31
    srai    t1, t1, 31
    srli    a0, a0, 2
    and     t2, t0, a1
    and     t6, t1, t3
    slli    a1, a1, 2
    bnez    a0, .Lmulq_loop
    add     a0, t2, t6
    srli    a0, a0, 15
    ret
.Lmulq_swap:
    # Peeled first 2 bits with a1 as multiplier, a0 as multiplicand (avoids extra swap mvs)
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a0, 1
    srai    t0, t0, 31
    srai    t1, t1, 31
    mv      t4, a0
    and     t2, t0, a0
    and     t6, t1, t3
    srli    a0, a1, 2
    slli    a1, t4, 2
    beqz    a0, .Lmulq_done
.Lmulq_loop:                    # 3-bit branchless dual-accumulator loop (0 Stall bubbles)
    slli    t0, a0, 31
    slli    t1, a0, 30
    slli    t3, a0, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t0, t0, a1
    slli    t4, a1, 1
    slli    t5, a1, 2
    add     t2, t2, t0
    and     t1, t1, t4
    and     t3, t3, t5
    srli    a0, a0, 3
    add     t6, t6, t1
    add     t2, t2, t3
    slli    a1, a1, 3
    bnez    a0, .Lmulq_loop
.Lmulq_done:
    add     a0, t2, t6
    srli    a0, a0, 15
    ret
    .size quiz_mulq15, .-quiz_mulq15

    .globl quiz_sinq
    .type quiz_sinq, @function
quiz_sinq:                      # a0 = P(x / Q) in Q15, x = a0 from 0 to Q
    addi    t0, a0, -1024
    mv      a7, a0              # a7 = x (preserved across all steps)
    lui     a5, 13              # a5 = 53248 (high part of A = 51421 = 53248 - 1827)
    beqz    t0, .Lsinq_max      # x == 1024 -> exact 32768; otherwise x in 0..1023 (10 bits)

    # --- Step 1: u2 = (x * x) >> 5  (10-bit branchless, 0 Stall bubbles) ---
    slli    t0, a7, 31
    slli    t1, a7, 30
    slli    t3, a7, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a7, 1
    slli    t5, a7, 2
    and     t2, t0, a7          # acc1 = bit0 * x
    and     t6, t1, t4          # acc2 = bit1 * (x << 1)
    and     t3, t3, t5          # p2
    slli    t0, a7, 28
    slli    t1, a7, 27
    add     t2, t2, t3          # acc1 += p2
    srai    t0, t0, 31
    srai    t1, t1, 31
    slli    t3, a7, 26
    slli    t4, a7, 3
    slli    t5, a7, 4
    srai    t3, t3, 31
    and     t0, t0, t4          # p3
    and     t1, t1, t5          # p4
    slli    t4, a7, 5
    add     t6, t6, t0          # acc2 += p3
    add     t2, t2, t1          # acc1 += p4
    and     t3, t3, t4          # p5
    slli    t0, a7, 25
    slli    t1, a7, 24
    add     t6, t6, t3          # acc2 += p5
    srai    t0, t0, 31
    srai    t1, t1, 31
    slli    t3, a7, 23
    slli    t4, a7, 6
    slli    t5, a7, 7
    srai    t3, t3, 31
    and     t0, t0, t4          # p6
    and     t1, t1, t5          # p7
    slli    t4, a7, 8
    add     t2, t2, t0          # acc1 += p6
    slli    t0, a7, 22
    slli    t5, a7, 9
    and     t3, t3, t4          # p8
    srai    t0, t0, 31
    add     t6, t6, t1          # acc2 += p7
    add     t2, t2, t3          # acc1 += p8
    and     t0, t0, t5          # p9
    addi    a5, a5, -1827       # a5 = A = 51421 (fills Stall slot)
    add     a6, t2, t6
    add     a6, a6, t0
    srli    a6, a6, 5           # a6 = u2 = (x * x) >> 5

    # --- Step 2: cu2 = 2269 * u2, d = cu2 >> 15, bu2 = (cu2 << 1) + (u2 << 14) ---
    # 2269 = 2048 + 256 - 32 - 4 + 1 (parallel shifts for Stall)
    # B = 20922 = 2 * C + 16384 => B * u2 = (cu2 << 1) + (u2 << 14)
    slli    t0, a6, 11          # 2048 * u2
    slli    t1, a6, 8           #  256 * u2
    slli    t2, a6, 5           #   32 * u2
    slli    t3, a6, 2           #    4 * u2
    add     t0, t0, t1          # 2304 * u2
    add     t2, t2, t3          #   36 * u2
    slli    a4, a6, 14          # 16384 * u2
    add     t0, t0, a6          # 2305 * u2
    sub     t0, t0, t2          # cu2 = 2269 * u2
    slli    t1, t0, 1           # 2 * C * u2
    srli    a2, t0, 15          # a2 = d = (C * u2) >> 15  (in 0..2269, <= 12 bits)
    slli    t4, a6, 1           # u2 << 1 (fills Stall slot before a4 += t1)
    add     a4, a4, t1          # a4 = B * u2 = 20922 * u2
    slli    t5, a6, 2           # u2 << 2 (fills Stall slot before using a2)

    # --- Step 3: ud = u2 * d  (unrolled 6 + 3 + 3 bits, <= 1 taken branch) ---
    slli    t0, a2, 31
    slli    t1, a2, 30
    slli    t3, a2, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t2, t0, a6
    and     t6, t1, t4
    and     t3, t3, t5
    slli    t0, a2, 28
    slli    t1, a2, 27
    add     t2, t2, t3
    srai    t0, t0, 31
    srai    t1, t1, 31
    slli    t3, a2, 26
    slli    t4, a6, 3
    slli    t5, a6, 4
    srai    t3, t3, 31
    and     t0, t0, t4
    and     t1, t1, t5
    slli    t4, a6, 5
    add     t6, t6, t0
    add     t2, t2, t1
    and     t3, t3, t4
    srli    a2, a2, 6
    slli    a1, a6, 6
    add     t6, t6, t3
    beqz    a2, .Lsinq_s3_done
    # bits 6..8
    slli    t0, a2, 31
    slli    t1, a2, 30
    slli    t3, a2, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t0, t0, a1
    slli    t4, a1, 1
    slli    t5, a1, 2
    add     t2, t2, t0
    and     t1, t1, t4
    and     t3, t3, t5
    srli    a2, a2, 3
    add     t6, t6, t1
    add     t2, t2, t3
    slli    a1, a1, 3
    beqz    a2, .Lsinq_s3_done
    # bits 9..11 (final)
    slli    t0, a2, 31
    slli    t1, a2, 30
    slli    t3, a2, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t0, t0, a1
    slli    t4, a1, 1
    slli    t5, a1, 2
    add     t2, t2, t0
    and     t1, t1, t4
    and     t3, t3, t5
    add     t6, t6, t1
    add     t2, t2, t3
.Lsinq_s3_done:

    # --- Step 4 -> Step 5 bridge: t2_val = A - ((bu2 - ud) >> 15) ---
    # Precompute Step 5 masks of x (a7) in Stall slots: ZERO stalls across bridge!
    add     t2, t2, t6          # ud = u2 * d
    slli    t0, a7, 31          # m0 of x
    slli    t1, a7, 30          # m1 of x
    sub     a4, a4, t2          # bu2 - ud = u2 * (B - d)
    srai    t0, t0, 31
    srai    t1, t1, 31
    srli    a4, a4, 15          # (u2 * t1) >> 15
    slli    t3, a7, 29          # m2 of x
    slli    a3, a7, 28          # m3 of x
    sub     a1, a5, a4          # a1 = t2 = A - ((u2 * t1) >> 15)
    srai    t3, t3, 31
    srai    a3, a3, 31

    # --- Step 5: p = (x * t2) >> 10  (10-bit branchless, 0 Stall bubbles) ---
    slli    t4, a1, 1
    slli    t5, a1, 2
    and     t2, t0, a1          # acc1 = p0
    and     t6, t1, t4          # acc2 = p1
    and     t3, t3, t5          # p2
    slli    t1, a7, 27          # m4
    slli    t4, a1, 3
    add     t2, t2, t3          # acc1 += p2
    srai    t1, t1, 31
    slli    t3, a7, 26          # m5
    slli    t5, a1, 4
    and     t0, a3, t4          # p3
    srai    t3, t3, 31
    and     t1, t1, t5          # p4
    slli    t4, a1, 5
    add     t6, t6, t0          # acc2 += p3
    add     t2, t2, t1          # acc1 += p4
    and     t3, t3, t4          # p5
    slli    t0, a7, 25          # m6
    slli    t1, a7, 24          # m7
    add     t6, t6, t3          # acc2 += p5
    srai    t0, t0, 31
    srai    t1, t1, 31
    slli    t3, a7, 23          # m8
    slli    t4, a1, 6
    slli    t5, a1, 7
    srai    t3, t3, 31
    and     t0, t0, t4          # p6
    and     t1, t1, t5          # p7
    slli    t4, a1, 8
    add     t2, t2, t0          # acc1 += p6
    slli    t0, a7, 22          # m9
    slli    t5, a1, 9
    and     t3, t3, t4          # p8
    srai    t0, t0, 31
    add     t6, t6, t1          # acc2 += p7
    add     t2, t2, t3          # acc1 += p8
    and     t0, t0, t5          # p9
    add     a0, t2, t6
    add     a0, a0, t0
    srli    a0, a0, 10          # p = (x * t2) >> 10
    ret
.Lsinq_max:
    lui     a0, 8               # sinq(1024) = 32768 (exact)
    ret
    .size quiz_sinq, .-quiz_sinq
