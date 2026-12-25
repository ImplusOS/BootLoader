BITS 16

%include "Stage2_Constants.inc"

section .text.stage2
global bios_stage2_start
extern bios_loader_main
extern __bss_start
extern __bss_end

bios_stage2_start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7000
    sti
    cld

    mov [boot_drive], dl

    mov di, __bss_start
    mov cx, __bss_end
    sub cx, di
    xor al, al
    rep stosb

    call enable_a20
    call collect_e820
    call setup_vbe

    cli
    extern gdt_descriptor
    lgdt [gdt_descriptor]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp CODE32_SEL:protected_start

enable_a20:
    mov ax, 0x2401
    int 0x15
    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al
    ret

collect_e820:
    pushad
    xor ebx, ebx
    xor bp, bp
.e820_next:
    mov eax, 0xE820
    mov ecx, 24
    mov edx, 0x534D4150
    mov di, BIOS_MEMORY_MAP_ADDRESS
    add di, bp
    int 0x15
    jc .e820_done
    cmp eax, 0x534D4150
    jne .e820_done
    test ecx, ecx
    jz .e820_skip
    add bp, 24
    inc dword [e820_count]
.e820_skip:
    cmp bp, BIOS_MEMORY_MAP_MAX * 24
    jae .e820_done
    test ebx, ebx
    jnz .e820_next
.e820_done:
    popad
    ret

; Pick the largest 32-bit linear mode up to 1920x1080.
setup_vbe:
    mov dword [vbe_controller], 'VBE2'
    mov di, vbe_controller
    mov ax, 0x4F00
    int 0x10
    cmp ax, 0x004F
    jne .none
    lfs si, [vbe_controller + 14]

.next_mode:
    mov cx, [fs:si]
    add si, 2
    cmp cx, 0xFFFF
    je .select

    push si
    push fs
    push cx
    mov di, vbe_candidate
    mov ax, 0x4F01
    int 0x10
    pop cx
    pop fs
    pop si
    cmp ax, 0x004F
    jne .next_mode

    mov ax, [vbe_candidate]             ; supported, colour, graphics, linear
    and ax, 0x0099
    cmp ax, 0x0099
    jne .next_mode
    cmp byte [vbe_candidate + 25], 32   ; bits per pixel
    jne .next_mode
    cmp byte [vbe_candidate + 27], 6    ; direct colour
    jne .next_mode
    cmp byte [vbe_candidate + 32], 16   ; red position: XRGB8888
    jne .next_mode
    movzx eax, word [vbe_candidate + 18]
    cmp eax, 1920
    ja .next_mode
    movzx edx, word [vbe_candidate + 20]
    cmp edx, 1080
    ja .next_mode
    mul edx
    cmp eax, [vbe_best_area]
    jbe .next_mode

    mov [vbe_best_area], eax
    mov [vbe_selected_mode], cx
    push si
    mov si, vbe_candidate
    mov di, vbe_mode_info
    mov cx, 256
    rep movsb
    pop si
    jmp .next_mode

.select:
    cmp dword [vbe_best_area], 0
    je .none
    mov ax, 0x4F02
    mov bx, [vbe_selected_mode]
    or bx, 0x4000
    int 0x10
    cmp ax, 0x004F
    je .done
.none:
    ; No usable mode: leave an all-zero description, i.e. no framebuffer.
    mov di, vbe_mode_info
    mov cx, 256
    xor al, al
    rep stosb
    mov word [vbe_selected_mode], 0
.done:
    ret

BITS 32
protected_start:
    mov ax, DATA32_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x90000

    call build_boot_params
    push dword BIOS_BOOT_INFO_ADDRESS
    call bios_loader_main
.halt:
    cli
    hlt
    jmp .halt

build_boot_params:
    mov edi, BIOS_BOOT_INFO_ADDRESS
    mov ecx, 128
    xor eax, eax
    rep stosd

    mov dword [BIOS_BOOT_INFO_ADDRESS + 0], BIOS_BOOT_PARAMS_SIGNATURE
    mov dword [BIOS_BOOT_INFO_ADDRESS + 4], 1
    mov al, [boot_drive]
    mov [BIOS_BOOT_INFO_ADDRESS + 8], al

    mov eax, [vbe_mode_info + 40]
    mov [BIOS_BOOT_INFO_ADDRESS + 24], eax
    
    movzx eax, word [vbe_mode_info + 18]
    mov [BIOS_BOOT_INFO_ADDRESS + 36], eax

    movzx eax, word [vbe_mode_info + 20]
    mov [BIOS_BOOT_INFO_ADDRESS + 40], eax

    movzx eax, word [vbe_mode_info + 16]
    movzx ecx, byte [vbe_mode_info + 25]
    shr ecx, 3
    test ecx, ecx
    jz .ppl_skip
    xor edx, edx
    div ecx
.ppl_skip:
    mov [BIOS_BOOT_INFO_ADDRESS + 44], eax

    movzx eax, word [vbe_selected_mode]
    mov [BIOS_BOOT_INFO_ADDRESS + 48], eax

    movzx eax, word [vbe_mode_info + 20]
    movzx ebx, word [vbe_mode_info + 16]
    mul ebx
    mov [BIOS_BOOT_INFO_ADDRESS + 32], eax

    mov dword [BIOS_BOOT_INFO_ADDRESS + 52], BIOS_MEMORY_MAP_ADDRESS
    mov eax, [e820_count]
    mov [BIOS_BOOT_INFO_ADDRESS + 60], eax

    mov dword [BIOS_BOOT_INFO_ADDRESS + 64], 24

    extern bios_read_sectors32
    mov dword [BIOS_BOOT_INFO_ADDRESS + 76], bios_read_sectors32
    extern bios_enter_kernel64
    mov dword [BIOS_BOOT_INFO_ADDRESS + 80], bios_enter_kernel64
    ret

section .data
global boot_drive
global e820_count

boot_drive: db 0
e820_count: dd 0

section .bss
global vbe_mode_info
global vbe_selected_mode

alignb 16
vbe_mode_info:      resb 256
vbe_candidate:      resb 256
vbe_controller:     resb 512
vbe_best_area:      resd 1
vbe_selected_mode:  resw 1
