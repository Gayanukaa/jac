impl win_import_dll(name: str, declared: (str | None), crt: str = "") -> str {
    import os;

    if declared {
        base = os.path.basename(declared.replace("\\", "/"));
        if base.lower().endswith(".dll") and base.lower() not in WIN_CRT_LIBRARIES {
            return WIN_DLL_ALIAS.get(base.lower(), base);
        }
    }
    if name == "__chkstk" or name in WIN_FLOOR_KERNEL32 {
        return "kernel32.dll";
    }
    if name.startswith(WIN_WS2_PREFIX) {
        return "ws2_32.dll";
    }
    return crt or WIN_CRT_DLL;
}

impl win_import_name(name: str, dll: str) -> str {
    if name.startswith(WIN_UCRT_PREFIX) {
        return name[len(WIN_UCRT_PREFIX):];
    }
    if name.startswith(WIN_WS2_PREFIX) {
        return name[len(WIN_WS2_PREFIX):];
    }
    if dll.lower() != WIN_CRT_DLL {
        return name;
    }
    return WIN_CRT_ALIAS.get(name, name);
}

impl _win_jmp_ir(triple: str = "") -> str {
    if triple.lower().startswith(("aarch64", "arm64")) {
        lines = [
            ".text",
            ".globl __jac_setjmp",
            ".p2align 2",
            "__jac_setjmp:",
            "stp x19, x20, [x0, #0]",
            "stp x21, x22, [x0, #16]",
            "stp x23, x24, [x0, #32]",
            "stp x25, x26, [x0, #48]",
            "stp x27, x28, [x0, #64]",
            "stp x29, x30, [x0, #80]",
            "mov x2, sp",
            "str x2, [x0, #96]",
            "stp d8, d9, [x0, #104]",
            "stp d10, d11, [x0, #120]",
            "stp d12, d13, [x0, #136]",
            "stp d14, d15, [x0, #152]",
            "mov w0, #0",
            "ret",
            ".globl __jac_longjmp",
            ".p2align 2",
            "__jac_longjmp:",
            "ldp x19, x20, [x0, #0]",
            "ldp x21, x22, [x0, #16]",
            "ldp x23, x24, [x0, #32]",
            "ldp x25, x26, [x0, #48]",
            "ldp x27, x28, [x0, #64]",
            "ldp x29, x30, [x0, #80]",
            "ldr x2, [x0, #96]",
            "mov sp, x2",
            "ldp d8, d9, [x0, #104]",
            "ldp d10, d11, [x0, #120]",
            "ldp d12, d13, [x0, #136]",
            "ldp d14, d15, [x0, #152]",
            "cmp w1, #0",
            "csinc w0, w1, wzr, ne",
            "ret",
            ".globl __chkstk",
            ".p2align 2",
            "__chkstk:",
            "lsl x16, x15, #4",
            "mov x17, sp",
            "1:",
            "sub x17, x17, #4096",
            "subs x16, x16, #4096",
            "ldr xzr, [x17]",
            "b.gt 1b",
            "ret"
        ];
        return "".join([f'module asm "{line}"\n' for line in lines]) + "\n";
    }
    lines = [
        ".text",
        ".globl __jac_setjmp",
        ".p2align 4",
        "__jac_setjmp:",
        "movq %rbx, 0(%rcx)",
        "movq %rbp, 8(%rcx)",
        "movq %rsi, 16(%rcx)",
        "movq %rdi, 24(%rcx)",
        "movq %r12, 32(%rcx)",
        "movq %r13, 40(%rcx)",
        "movq %r14, 48(%rcx)",
        "movq %r15, 56(%rcx)",
        "leaq 8(%rsp), %rax",
        "movq %rax, 64(%rcx)",
        "movq (%rsp), %rax",
        "movq %rax, 72(%rcx)",
        "movups %xmm6, 80(%rcx)",
        "movups %xmm7, 96(%rcx)",
        "movups %xmm8, 112(%rcx)",
        "movups %xmm9, 128(%rcx)",
        "movups %xmm10, 144(%rcx)",
        "movups %xmm11, 160(%rcx)",
        "movups %xmm12, 176(%rcx)",
        "movups %xmm13, 192(%rcx)",
        "movups %xmm14, 208(%rcx)",
        "movups %xmm15, 224(%rcx)",
        "xorl %eax, %eax",
        "retq",
        ".globl __jac_longjmp",
        ".p2align 4",
        "__jac_longjmp:",
        "movl %edx, %eax",
        "testl %eax, %eax",
        "jne 1f",
        "movl $1, %eax",
        "1:",
        "movq 0(%rcx), %rbx",
        "movq 8(%rcx), %rbp",
        "movq 16(%rcx), %rsi",
        "movq 24(%rcx), %rdi",
        "movq 32(%rcx), %r12",
        "movq 40(%rcx), %r13",
        "movq 48(%rcx), %r14",
        "movq 56(%rcx), %r15",
        "movups 80(%rcx), %xmm6",
        "movups 96(%rcx), %xmm7",
        "movups 112(%rcx), %xmm8",
        "movups 128(%rcx), %xmm9",
        "movups 144(%rcx), %xmm10",
        "movups 160(%rcx), %xmm11",
        "movups 176(%rcx), %xmm12",
        "movups 192(%rcx), %xmm13",
        "movups 208(%rcx), %xmm14",
        "movups 224(%rcx), %xmm15",
        "movq 64(%rcx), %rsp",
        "jmpq *72(%rcx)"
    ];
    return "".join([f'module asm "{line}"\n' for line in lines]) + "\n";
}

impl win_floor_ir(triple: str = "") -> str {
    return "; --- Windows floor ---\n" + _win_jmp_ir(triple) + WIN_FLOOR_IR;
}
