BITS 32

%include "Stage2_Constants.inc"

section .text
global bios_read_sectors32
global bios_enter_kernel64

; int bios_read_sectors32(uint32_t drive, uint32_t lba_low, uint32_t lba_high,
;                         uint32_t count, void *buffer)
; count is at most BIOS_READ_MAX_SECTORS.
bios_read_sectors32:
    mov [pm_saved_ebx], ebx
    mov [pm_saved_esi], esi
    mov [pm_saved_edi], edi
    mov [pm_saved_ebp], ebp
    mov [pm_saved_esp], esp
    mov eax, [esp + 4]
    mov [rm_drive], al
    mov eax, [esp + 8]
    mov [rm_dap + 8], eax
    mov eax, [esp + 12]
    mov [rm_dap + 12], eax
    mov eax, [esp + 16]
    mov [rm_count], ax
    mov eax, [esp + 20]
    mov [rm_dest], eax

    cli
    jmp CODE16_SEL:protected16_to_real

BITS 16
protected16_to_real:
    ; Real mode needs 64 KiB segment limits.
    mov ax, DATA16_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov eax, cr0
    and eax, 0xFFFFFFFE
    mov cr0, eax
    jmp 0x0000:real_mode_read

real_mode_read:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x6F00
    sti

    mov byte [rm_tries], 3
.try:
    mov ax, [rm_count]
    mov [rm_dap + 2], ax
    mov si, rm_dap
    mov ah, 0x42
    mov dl, [rm_drive]
    int 0x13
    mov byte [rm_status], 0
    jnc .done
    mov byte [rm_status], 1
    dec byte [rm_tries]
    jz .done
    xor ah, ah
    mov dl, [rm_drive]
    int 0x13
    jmp .try
.done:
    cli
    cld
    lgdt [gdt_descriptor]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp CODE32_SEL:protected_read_return

BITS 32
protected_read_return:
    mov ax, DATA32_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, [pm_saved_esp]

    cmp byte [rm_status], 0
    jne .error
    mov esi, BIOS_BOUNCE_ADDRESS
    mov edi, [rm_dest]
    movzx ecx, word [rm_count]
    shl ecx, 9 - 2
    rep movsd
    mov ebx, [pm_saved_ebx]
    mov esi, [pm_saved_esi]
    mov edi, [pm_saved_edi]
    mov ebp, [pm_saved_ebp]
    xor eax, eax
    ret
.error:
    mov ebx, [pm_saved_ebx]
    mov esi, [pm_saved_esi]
    mov edi, [pm_saved_edi]
    mov ebp, [pm_saved_ebp]
    mov eax, -1
    ret

; void bios_enter_kernel64(uint64_t entry, uint32_t boot_info, uint32_t pml4)
bios_enter_kernel64:
    cli
    mov eax, [esp + 4]
    mov [kernel_entry32], eax
    mov eax, [esp + 8]
    mov [kernel_entry32 + 4], eax
    mov eax, [esp + 12]
    mov [kernel_boot_info32], eax
    mov ebx, [esp + 16]

    ; The BIOS left the 8259 lines on vectors 8-15 and 0x70-0x77.
    mov al, 0xFF
    out 0x21, al
    out 0xA1, al

    mov eax, cr4
    or eax, (1 << 5) | (1 << 9) | (1 << 10)     ; PAE, OSFXSR, OSXMMEXCPT
    mov cr4, eax

    mov cr3, ebx

    mov ecx, 0xC0000080
    rdmsr
    or eax, 1 << 8
    wrmsr

    mov eax, cr0
    and eax, ~((1 << 2) | (1 << 3))             ; EM, TS
    or eax, (1 << 31) | (1 << 1)                ; PG, MP
    mov cr0, eax

    jmp CODE64_SEL:long_mode_start

BITS 64
long_mode_start:
    mov ax, DATA32_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov rsp, 0x90000 - 8        ; as after a call
    xor ebp, ebp
    mov rdi, qword [rel kernel_boot_info32]
    mov rax, qword [rel kernel_entry32]
    jmp rax

BITS 32
section .data
align 8
global gdt_start
global gdt_end
global gdt_descriptor

gdt_start:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
    dq 0x00009A000000FFFF
    dq 0x00AF9A000000FFFF
    dq 0x000092000000FFFF
gdt_end:

gdt_descriptor:
    dw gdt_end - gdt_start - 1
    dd gdt_start

global pm_saved_esp
global pm_saved_ebx
global pm_saved_esi
global pm_saved_edi
global pm_saved_ebp
global rm_dest
global rm_drive
global rm_status
global rm_dap

kernel_entry32: dq 0
kernel_boot_info32: dq 0
pm_saved_esp: dd 0
pm_saved_ebx: dd 0
pm_saved_esi: dd 0
pm_saved_edi: dd 0
pm_saved_ebp: dd 0
rm_dest: dd 0
rm_count: dw 0
rm_tries: db 0
rm_drive: db 0
rm_status: db 0
rm_dap:
    db 0x10
    db 0
    dw 0
    dw 0
    dw BIOS_BOUNCE_SEGMENT
    dq 0
