BITS 16
ORG 0x7C00

KERNEL_SECTORS equ 3

serial_port equ 0x03F8
boot_drive: db 0

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov [boot_drive], dl
    push dx
    call init_serial
    pop dx

    mov byte [boot_retry], 2

load_kernel:
    mov ax, 0x1000
    mov es, ax
    xor bx, bx
    mov ah, 0x02
    mov al, KERNEL_SECTORS
    mov ch, 0
    mov cl, 2
    mov dh, 0
    mov dl, [boot_drive]
    int 0x13
    jc .retry

    jmp 0x1000:0x0000

.retry:
    dec byte [boot_retry]
    jnz load_kernel
    mov si, safe_mode_msg
    call print_string
    call safe_mode

safe_mode:
    mov si, safe_mode_prompt
    call print_string
.safe_loop:
    hlt
    jmp .safe_loop

boot_fail:
    mov si, boot_fail_msg
    call print_string
    hlt

print_string:
    mov ah, 0x0E
.next_char:
    lodsb
    cmp al, 0
    je .done
    int 0x10
    mov dx, serial_port
    out dx, al
    jmp .next_char
.done:
    ret

init_serial:
    mov dx, serial_port+3
    mov al, 0x80
    out dx, al
    mov dx, serial_port
    mov al, 0x03
    out dx, al
    mov dx, serial_port+1
    xor al, al
    out dx, al
    mov dx, serial_port+3
    mov al, 0x03
    out dx, al
    mov dx, serial_port+2
    mov al, 0xC7
    out dx, al
    ret

safe_mode_msg db "Boot failed twice, entering RAM safe mode", 0x0D, 0x0A, 0
safe_mode_prompt db "SAFE MODE: no disk available, using RAM only", 0x0D, 0x0A, 0
boot_fail_msg db "FDNIX boot failure", 0
boot_retry db 0

times 510-($-$$) db 0
    dw 0xAA55
