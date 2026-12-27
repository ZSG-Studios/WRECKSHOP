.section .rodata.core_image,"",@
.p2align 4
.globl core_image
core_image:
.incbin "System.Private.CoreLib.dll"
.size core_image,5372712

# Private link-time marker. Traps until the packer replaces this body.
.section .text.copy_passive,"",@
.globl copy_passive
.type copy_passive,@function
copy_passive:
    .functype copy_passive (i32, i32, i32) -> ()
    unreachable
    end_function
