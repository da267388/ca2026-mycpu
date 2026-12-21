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
    # 1197 = 133 * 9 = ((128 + 4 + 1) * 8) + (128 + 4 + 1)
    # 1197 * p + o = (133p << 3) + (133p + o) -> 7 ALU insts, overlaps <<3 with +o
    slli    t0, a0, 7           # 128 * p
    slli    t1, a0, 2           #   4 * p
    add     t0, t0, a0          # 129 * p
    add     t0, t0, t1          # 133 * p
    slli    t1, t0, 3           # 1064 * p
    add     a1, a1, t0          # 133 * p + o  (parallel with slli 3 on Stall)
    add     a0, t1, a1          # 1197 * p + o
    ret
    .size quiz_rank, .-quiz_rank

    .globl quiz_slot
    .type quiz_slot, @function
quiz_slot:                      # a0 = quiz_states + 130 * i, i = a0
    # 130 * i = (i << 7) + (i << 1); interleave lui with shifts for Stall
    lui     t2, %hi(quiz_states)
    slli    t0, a0, 7           # 128 * i
    slli    t1, a0, 1           #   2 * i
    addi    t2, t2, %lo(quiz_states)
    add     t0, t0, t1          # 130 * i
    add     a0, t2, t0          # quiz_states + 130 * i
    ret
    .size quiz_slot, .-quiz_slot

    .globl quiz_state_copy
    .type quiz_state_copy, @function
quiz_state_copy:                # element dst = element src, dst = a0, src = a1 (even)
    beq     a0, a1, .Lcopy_ret  # fast path when dst == src
    lui     t6, %hi(quiz_states)
    slli    t0, a0, 7
    slli    t1, a0, 1
    slli    t2, a1, 7
    slli    t3, a1, 1
    addi    t6, t6, %lo(quiz_states)
    add     a0, t0, t1          # dst * 130
    add     a1, t2, t3          # src * 130
    add     a0, a0, t6          # dst_ptr
    add     a1, a1, t6          # src_ptr

    # Fully unrolled 32 words + 1 halfword in 4 batches of 8 words (0 load-use stalls)
    lw      t0, 0(a1)
    lw      t1, 4(a1)
    lw      t2, 8(a1)
    lw      t3, 12(a1)
    lw      t4, 16(a1)
    lw      t5, 20(a1)
    lw      t6, 24(a1)
    lw      a2, 28(a1)
    sw      t0, 0(a0)
    sw      t1, 4(a0)
    sw      t2, 8(a0)
    sw      t3, 12(a0)
    sw      t4, 16(a0)
    sw      t5, 20(a0)
    sw      t6, 24(a0)
    sw      a2, 28(a0)

    lw      t0, 32(a1)
    lw      t1, 36(a1)
    lw      t2, 40(a1)
    lw      t3, 44(a1)
    lw      t4, 48(a1)
    lw      t5, 52(a1)
    lw      t6, 56(a1)
    lw      a2, 60(a1)
    sw      t0, 32(a0)
    sw      t1, 36(a0)
    sw      t2, 40(a0)
    sw      t3, 44(a0)
    sw      t4, 48(a0)
    sw      t5, 52(a0)
    sw      t6, 56(a0)
    sw      a2, 60(a0)

    lw      t0, 64(a1)
    lw      t1, 68(a1)
    lw      t2, 72(a1)
    lw      t3, 76(a1)
    lw      t4, 80(a1)
    lw      t5, 84(a1)
    lw      t6, 88(a1)
    lw      a2, 92(a1)
    sw      t0, 64(a0)
    sw      t1, 68(a0)
    sw      t2, 72(a0)
    sw      t3, 76(a0)
    sw      t4, 80(a0)
    sw      t5, 84(a0)
    sw      t6, 88(a0)
    sw      a2, 92(a0)

    lw      t0, 96(a1)
    lw      t1, 100(a1)
    lw      t2, 104(a1)
    lw      t3, 108(a1)
    lw      t4, 112(a1)
    lw      t5, 116(a1)
    lw      t6, 120(a1)
    lw      a2, 124(a1)
    lhu     a3, 128(a1)
    sw      t0, 96(a0)
    sw      t1, 100(a0)
    sw      t2, 104(a0)
    sw      t3, 108(a0)
    sw      t4, 112(a0)
    sw      t5, 116(a0)
    sw      t6, 120(a0)
    sw      a2, 124(a0)
    sh      a3, 128(a0)
.Lcopy_ret:
    ret
    .size quiz_state_copy, .-quiz_state_copy

    .globl quiz_mul16
    .type quiz_mul16, @function
quiz_mul16:                     # a0 = a * b, a = a0, b = a1 from -4096 to 4096
    bgez    a1, .Lm16_pos       # fold sign of b into a -> unsigned |b| in 0..4096
    sub     a1, zero, a1
    sub     a0, zero, a0
.Lm16_pos:
    # Peeled first 3 bits + 3-bit branchless dual-accumulator loop (0 Stall bubbles)
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t2, t0, a0
    and     t6, t1, t4
    and     t3, t3, t5
    srli    a1, a1, 3
    slli    a0, a0, 3
    add     t2, t2, t3
    beqz    a1, .Lm16_done
.Lm16_loop:
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t0, t0, a0
    slli    t4, a0, 1
    slli    t5, a0, 2
    add     t2, t2, t0
    and     t1, t1, t4
    and     t3, t3, t5
    srli    a1, a1, 3
    add     t6, t6, t1
    add     t2, t2, t3
    slli    a0, a0, 3
    bnez    a1, .Lm16_loop
.Lm16_done:
    add     a0, t2, t6
    ret
    .size quiz_mul16, .-quiz_mul16

    .globl quiz_net
    .type quiz_net, @function
quiz_net:                       # a0 = the sine of u in Q4.12, u = a0, tables at a1
    # Zero-stack leaf: a7 = u, a6 = p_cur (&W[j]), a3 = p + 16 (loop end; TAB[0] at 34(a3)), a5 = acc
    lh      a5, 48(a1)          # B2
    mv      a7, a0              # u
    mv      a6, a1              # p_cur
    addi    a3, a1, 16          # p + 16
    slli    a5, a5, 12          # acc = B2 * 4096
.Lnet_loop:
    # ---- Step 1: z = ((W[j] * u) >> 12) + B[j] (4-bit unrolled 4+4+loop on unsigned u) ----
    lh      a0, 0(a6)           # W[j]
    slli    t0, a7, 31
    slli    t1, a7, 30
    slli    t3, a7, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t2, t0, a0
    slli    a2, a7, 28
    and     t6, t1, t4
    slli    t4, a0, 3
    srai    a2, a2, 31
    and     t3, t3, t5
    srli    a1, a7, 4
    and     a2, a2, t4
    slli    a0, a0, 4
    add     t2, t2, t3
    add     t6, t6, a2
    beqz    a1, .Lnet_m1_done
    # bits 4..7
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
    beqz    a1, .Lnet_m1_done
.Lnet_m1_loop:                  # bits 8..11 (and bit 12 only when u == 4096)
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
    bnez    a1, .Lnet_m1_loop
.Lnet_m1_done:
    lh      t1, 16(a6)          # B[j]
    add     t0, t2, t6          # W[j] * u
    lui     t3, 4               # 16384
    srai    t0, t0, 12          # (W[j] * u) >> 12
    add     t1, t1, t3          # B[j] + 16384
    add     t0, t0, t1          # t = z + 16384
    srli    t4, t0, 15          # nonzero iff t < 0 or t >= 32768 (single clamp test!)
    srli    t1, t0, 10          # preshift i = t >> 10 (fills Stall/EB slots)
    andi    a1, t0, 1023        # preshift f = t & 1023
    bnez    t4, .Lnet_clamp     # rare out-of-range clamp (~9.6%)

    # ---- Step 2 (mid): act = TAB[i] + ((d * f) >> 10) ----
    slli    t1, t1, 1           # 2 * i
    add     t1, a3, t1          # p + 16 + 2 * i
    lh      a4, 34(t1)          # TAB[i]     (p + 50 + 2 * i)
    lh      a0, 36(t1)          # TAB[i + 1] (p + 52 + 2 * i)
    beqz    a1, .Lnet_act_a4    # f == 0 -> act = TAB[i]
    sub     a0, a0, a4          # d = TAB[i + 1] - TAB[i]
    beqz    a0, .Lnet_act_a4    # d == 0 -> act = TAB[i]
    # Single unsigned compare: if 0 < d < f, swap so smaller unsigned d is multiplier
    bgeu    a0, a1, .Lnet_m2_go
    mv      t0, a0
    mv      a0, a1
    mv      a1, t0
.Lnet_m2_go:
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    slli    t4, a0, 1
    slli    t5, a0, 2
    and     t2, t0, a0
    and     t6, t1, t4
    and     t3, t3, t5
    srli    a1, a1, 3
    slli    a0, a0, 3
    add     t2, t2, t3
    beqz    a1, .Lnet_m2_done
.Lnet_m2_loop:
    slli    t0, a1, 31
    slli    t1, a1, 30
    slli    t3, a1, 29
    srai    t0, t0, 31
    srai    t1, t1, 31
    srai    t3, t3, 31
    and     t0, t0, a0
    slli    t4, a0, 1
    slli    t5, a0, 2
    add     t2, t2, t0
    and     t1, t1, t4
    and     t3, t3, t5
    srli    a1, a1, 3
    add     t6, t6, t1
    add     t2, t2, t3
    slli    a0, a0, 3
    bnez    a1, .Lnet_m2_loop
.Lnet_m2_done:
    add     t0, t2, t6
    lh      a1, 32(a6)          # V[j] (load early to hide latency)
    srai    t0, t0, 10
    add     a0, a4, t0          # act = TAB[i] + ((d * f) >> 10)

    # ---- Step 3: acc += V[j] * act (4-bit unrolled 4+4+loop, directly into a5 + t6) ----
.Lnet_m3_start:
    bgez    a1, .Lnet_m3_pos
    sub     a1, zero, a1
    sub     a0, zero, a0
.Lnet_m3_pos:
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
    add     a5, a5, t0
    and     a2, a2, t4
    srli    a1, a1, 4
    add     a5, a5, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    beqz    a1, .Lnet_m3_done
    # bits 4..7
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
    add     a5, a5, t0
    and     a2, a2, t4
    add     t6, t6, t1
    srli    a1, a1, 4
    add     a5, a5, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    beqz    a1, .Lnet_m3_done
.Lnet_m3_loop:                  # bits 8+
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
    add     a5, a5, t0
    and     a2, a2, t4
    add     t6, t6, t1
    srli    a1, a1, 4
    add     a5, a5, t3
    add     t6, t6, a2
    slli    a0, a0, 4
    bnez    a1, .Lnet_m3_loop
.Lnet_m3_done:
    addi    a6, a6, 2
    add     a5, a5, t6
    bne     a6, a3, .Lnet_loop
    srai    a0, a5, 12
    ret

    # Out-of-line handlers for clamped t and zero d/f
.Lnet_clamp:
    bltz    t0, .Lnet_clamp_lo
    lh      a4, 96(a3)          # TAB[31] (p + 112)
    lh      t0, 98(a3)          # TAB[32] (p + 114)
    lh      a1, 32(a6)          # V[j]
    sub     t0, t0, a4          # d = TAB[32] - TAB[31]
    slli    t1, t0, 10          # d * 1024
    sub     t0, t1, t0          # d * 1023
    srai    t0, t0, 10          # (d * 1023) >> 10
    add     a0, a4, t0          # act
    j       .Lnet_m3_start
.Lnet_clamp_lo:
    lh      a0, 34(a3)          # TAB[0] (p + 50)
    lh      a1, 32(a6)          # V[j]
    j       .Lnet_m3_start
.Lnet_act_a4:
    mv      a0, a4
    lh      a1, 32(a6)          # V[j]
    j       .Lnet_m3_start
    .size quiz_net, .-quiz_net

    .globl quiz_dfs
    .type quiz_dfs, @function
quiz_dfs:                       # a0 = sum over m = n..0 of (x ^ m), n = a0, x = a1
    beqz    a0, .Ldfs_zero
    mv      a2, a1              # a2 = running accumulator (starts at x ^ 0 = x)
.Ldfs_rec:                      # 16-byte frame per level, saving only ra at 0(sp)
    addi    sp, sp, -16
    xor     t0, a1, a0          # x ^ m
    addi    a0, a0, -1          # m - 1
    sw      ra, 0(sp)           # lowest word of 16-byte frame -> used >= 16 * n (dist(sp)=3, 0 stall)
    add     a2, a2, t0          # acc += (x ^ m) (dist(t0)=3, 0 stall)
    beqz    a0, .Ldfs_leaf      # dist(a0)=3 -> 0 stall on Stall & EarlyBranch
    jal     ra, .Ldfs_rec
    lw      ra, 0(sp)
    addi    sp, sp, 16
    ret
.Ldfs_leaf:
    mv      a0, a2              # ra was never overwritten at leaf -> skip lw ra
    addi    sp, sp, 16
    ret
.Ldfs_zero:
    mv      a0, a1
    ret
    .size quiz_dfs, .-quiz_dfs
