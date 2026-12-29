#ifndef YOKO_IOS_ARM_STACK_H
#define YOKO_IOS_ARM_STACK_H

/* V8 and PartitionAlloc both pass two opaque arguments and a visitor in r2.
   save ten words so the visitor sees the spill area at an aligned sp */
#if defined(__thumb__)
#define YK_STACK_MODE(symbol) ".thumb\n.thumb_func _" #symbol "\n"
#else
#define YK_STACK_MODE(symbol) ".arm\n"
#endif

#define YK_STACK_VISITOR(symbol)                           \
    asm(".text\n.syntax unified\n.p2align 2\n"             \
        ".private_extern _" #symbol "\n"                  \
        ".globl _" #symbol "\n"                           \
        YK_STACK_MODE(symbol)                             \
        "_" #symbol ":\n"                                 \
        "push {r3-r11, lr}\n"                             \
        "mov ip, r2\n"                                    \
        "mov r2, sp\n"                                    \
        "blx ip\n"                                        \
        "add sp, #36\n"                                   \
        "pop {pc}\n")

#endif
