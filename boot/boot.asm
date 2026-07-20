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

    call try_load_kernel
    call safe_mode

try_load_kernel:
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
    ret

safe_mode:
    mov si, safe_mode_msg
    call print_string
.safe_loop:
    mov si, safe_mode_prompt
    call print_string
    call read_line
    cmp byte [line], 0
    je .safe_loop
    call parse_safe_command
    jmp .safe_loop

parse_safe_command:
    mov si, line
    mov al, [si]
    cmp al, 'l'
    jne .check_s
    cmp byte [si+1], 'd'
    jne .unknown_safe_cmd
    call cmd_list_drives
    ret

.check_s:
    cmp al, 's'
    jne .check_m
    cmp byte [si+1], 'y'
    jne .check_sulk
    cmp byte [si+2], 's'
    jne .unknown_safe_cmd
    cmp byte [si+3], 'h'
    jne .unknown_safe_cmd
    cmp byte [si+4], 'l'
    jne .unknown_safe_cmd
    cmp byte [si+5], 't'
    jne .unknown_safe_cmd
    call cmd_syshlt
    ret

.check_sulk:
    cmp byte [si+1], 'u'
    jne .unknown_safe_cmd
    cmp byte [si+2], 'l'
    jne .unknown_safe_cmd
    cmp byte [si+3], 'k'
    jne .unknown_safe_cmd
    call cmd_sulk
    ret

.check_m:
    cmp al, 'm'
    jne .check_b
    cmp byte [si+1], 'n'
    jne .unknown_safe_cmd
    cmp byte [si+2], 't'
    jne .unknown_safe_cmd
    call cmd_mount
    ret

.check_b:
    cmp al, 'b'
    jne .unknown_safe_cmd
    cmp byte [si+1], 'k'
    jne .unknown_safe_cmd
    cmp byte [si+2], 'n'
    jne .unknown_safe_cmd
    call cmd_boot_kernel
    ret

.unknown_safe_cmd:
    mov si, unknown_safe_cmd_msg
    call print_string
    ret

cmd_list_drives:
    mov si, list_drives_msg
    call print_string
    mov al, [boot_drive]
    cmp al, 0x80
    jb .floppy
    mov si, drive_hdd_msg
    call print_string
    jmp .done_list_drives
.floppy:
    mov si, drive_floppy_msg
    call print_string
.done_list_drives:
    ret

cmd_syshlt:
    mov si, syshlt_msg
    call print_string
    cli
.hlt_loop:
    hlt
    jmp .hlt_loop

cmd_mount:
    mov si, mounting_msg
    call print_string
    call try_load_kernel
    mov si, mount_fail_msg
    call print_string
    ret

cmd_boot_kernel:
    mov si, booting_msg
    call print_string
    call try_load_kernel
    mov si, boot_fail_msg
    call print_string
    ret

cmd_sulk:
    mov si, sulk_msg
    call print_string
    call try_load_kernel
    mov si, sulk_fail_msg
    call print_string
    ret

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

read_line:
    mov di, line
.read_char:
    mov ah, 0x00
    int 0x16
    cmp al, 0x0D
    je .done_line
    cmp al, 0x08
    je .backspace
    stosb
    mov ah, 0x0E
    mov bh, 0
    mov bl, 7
    int 0x10
    jmp .read_char
.backspace:
    cmp di, line
    je .read_char
    dec di
    mov ah, 0x0E
    mov al, ' '
    mov bh, 0
    mov bl, 7
    int 0x10
    mov ah, 0x0E
    mov al, 0x08
    int 0x10
    jmp .read_char
.done_line:
    mov byte [di], 0
    mov si, newline
    call print_string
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

safe_mode_msg db "SAFE", 0x0D, 0x0A, 0
safe_mode_prompt db "> ", 0
unknown_safe_cmd_msg db "?", 0x0D, 0x0A, 0
list_drives_msg db "D", 0x0D, 0x0A, 0
drive_floppy_msg db "F", 0x0D, 0x0A, 0
drive_hdd_msg db "H", 0x0D, 0x0A, 0
syshlt_msg db "H", 0x0D, 0x0A, 0
mounting_msg db "L", 0x0D, 0x0A, 0
booting_msg db "B", 0x0D, 0x0A, 0
sulk_msg db "S", 0x0D, 0x0A, 0
sulk_fail_msg db "F", 0x0D, 0x0A, 0
mount_fail_msg db "F", 0x0D, 0x0A, 0
boot_fail_msg db "E", 0x0D, 0x0A, 0
boot_retry db 0
line times 8 db 0

newline db 0x0D, 0x0A, 0

times 510-($-$$) db 0
    dw 0xAA55
