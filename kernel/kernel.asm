BITS 16
ORG 0x0000

FS_START_SECTOR equ 5
SB_MAGIC equ 0
SB_BLOCK_SIZE equ 4
SB_BLOCKS equ 8
SB_INODE_TABLE_START equ 12
SB_DATA_START equ 16
SB_ROOT_INODE equ 20
SB_FREE_BLOCKS equ 24
SB_SIZE equ 28
INODE_SIZE equ 32
INODE_NUMBER equ 0
INODE_MODE equ 4
INODE_UID equ 6
INODE_GID equ 8
INODE_SIZE_FIELD equ 10
INODE_DIRECT equ 12
INODE_NAME equ 16
INODES_PER_BLOCK equ 16
ROOT_INODE equ 1
ENTRY_SIZE equ 20
MAX_LINE equ 80
SERIAL_PORT equ 0x03F8
DRIVE_SECTORS equ 18
DRIVE_HEADS equ 2
SECTORS_PER_CYLINDER equ DRIVE_SECTORS * DRIVE_HEADS

start:
    cli
    mov ax, 0x1000
    mov ds, ax
    mov es, ax
    mov ax, 0x2000
    mov ss, ax
    mov sp, 0xFFFE
    mov [boot_drive], dl
    sti

    call load_superblock
    mov si, hello_msg
    call print_string
    call shell_loop

hang:
    hlt
    jmp hang

shell_loop:
    mov si, prompt
    call print_string
    call read_line
    cmp byte [line], 0
    je shell_loop
    call parse_command
    jmp shell_loop

parse_command:
    mov si, line
    lodsb
    cmp al, 'l'
    jne .check_cat
    lodsb
    cmp al, 's'
    jne .unknown_cmd
    call cmd_ls
    ret

.check_cat:
    mov si, line
    lodsb
    cmp al, 'c'
    jne .unknown_cmd
    lodsb
    cmp al, 'a'
    jne .unknown_cmd
    lodsb
    cmp al, 't'
    jne .unknown_cmd
    mov si, line
    add si, 4
    call cmd_cat
    ret

.unknown_cmd:
    mov si, unknown_cmd
    call print_string
    ret

cmd_ls:
    call list_root
    ret

cmd_cat:
    mov di, arg_buffer
    call copy_arg
    call find_root_inode
    cmp ax, 0
    je .not_found
    push ax
    call print_file
    pop ax
    ret
.not_found:
    mov si, not_found_msg
    call print_string
    ret

copy_arg:
    mov si, line
    add si, 4
    mov di, arg_buffer
.copy_loop:
    lodsb
    cmp al, 0
    je .done
    stosb
    jmp .copy_loop
.done:
    mov byte [di], 0
    ret

list_root:
    mov bx, [superblock_buf+SB_DATA_START]
    call read_fs_block
    mov si, block_buf
    xor dx, dx
.next_entry:
    mov ax, [si]
    cmp ax, 0
    je .done_list
    mov di, si
    add di, 4
    call print_entry_name
    add si, ENTRY_SIZE
    jmp .next_entry
.done_list:
    mov si, newline
    call print_string
    ret

print_entry_name:
    mov cx, 16
.next_char:
    mov al, [di]
    cmp al, 0
    je .done_name
    mov ah, 0x0E
    mov bh, 0
    mov bl, 7
    int 0x10
    inc di
    loop .next_char
.done_name:
    mov al, ' '
    mov ah, 0x0E
    int 0x10
    ret

find_root_inode:
    mov bx, [superblock_buf+SB_DATA_START]
    call read_fs_block
    mov si, block_buf
    mov di, arg_buffer
.find_loop:
    mov ax, [si]
    cmp ax, 0
    je .not_found
    mov cx, 16
    mov bx, si
    add bx, 4
    push si
    push di
    call string_equal
    pop di
    pop si
    cmp al, 1
    jne .skip
    mov ax, [si]
    ret
.skip:
    add si, ENTRY_SIZE
    jmp .find_loop
.not_found:
    xor ax, ax
    ret

string_equal:
    mov al, [di]
    cmp al, 0
    je .check_end
    mov ah, [bx]
    cmp ah, 0
    je .not_equal
    cmp al, ah
    jne .not_equal
    inc di
    inc bx
    jmp string_equal
.check_end:
    cmp byte [bx], 0
    jne .not_equal
    mov al, 1
    ret
.not_equal:
    xor al, al
    ret

print_file:
    ; AX contains inode number
    call read_inode
    mov bx, [inode_buf+INODE_MODE]
    test bx, 0x8000
    jz .not_regular
    mov si, [inode_buf+INODE_DIRECT]
    mov bx, si
    call read_fs_block
    mov cx, [inode_buf+INODE_SIZE_FIELD]
    mov si, block_buf
.print_loop:
    cmp cx, 0
    je .done_file
    mov al, [si]
    mov ah, 0x0E
    int 0x10
    inc si
    dec cx
    jmp .print_loop
.done_file:
    mov si, newline
    call print_string
    ret
.not_regular:
    mov si, directory_msg
    call print_string
    ret

read_inode:
    ; AX = inode number
    mov bx, [superblock_buf+SB_INODE_TABLE_START]
    mov cx, INODES_PER_BLOCK
    xor dx, dx
    div cx                  ; AX = block index, DX = inode offset index
    add bx, ax              ; block number = inode table start + block index
    mov ax, INODE_SIZE
    mul dx                  ; AX = byte offset in block
    mov si, ax
    call read_fs_block
    add si, block_buf       ; point SI to the inode within the block
    mov di, inode_buf
    mov cx, INODE_SIZE
    rep movsb
    ret

load_superblock:
    mov bx, 0
    call read_fs_block
    mov di, superblock_buf
    mov si, block_buf
    mov cx, SB_SIZE
    rep movsb
    ret

read_fs_block:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov ax, bx
    add ax, FS_START_SECTOR
    mov bx, ax
    call lba_to_chs
    mov ax, 0x1000
    mov es, ax
    mov ah, 0x02
    mov al, 1
    mov dl, [boot_drive]
    mov bx, block_buf
    int 0x13
    jc disk_error

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

lba_to_chs:
    xor dx, dx
    mov cx, SECTORS_PER_CYLINDER
    div cx                ; AX = cylinder, DX = sector within cylinder
    mov ch, al
    mov ax, dx
    xor dx, dx
    mov cl, DRIVE_SECTORS
    div cl                ; AL = head, AH = sector index
    mov dh, al
    mov cl, ah
    inc cl
    ret

disk_error:
    mov si, disk_error_msg
    call print_string
    jmp hang

print_string:
    mov ah, 0x0E
.next_char:
    lodsb
    cmp al, 0
    je .done
    int 0x10
    jmp .next_char
.done:
    ret

init_serial:
    mov dx, SERIAL_PORT+3
    mov al, 0x80
    out dx, al
    mov dx, SERIAL_PORT
    mov al, 0x03
    out dx, al
    mov dx, SERIAL_PORT+1
    xor al, al
    out dx, al
    mov dx, SERIAL_PORT+3
    mov al, 0x03
    out dx, al
    mov dx, SERIAL_PORT+2
    mov al, 0xC7
    out dx, al
    ret

read_line:
    mov di, line
.read_char:
    mov ah, 0x00
    int 0x16
    cmp al, 0x0D
    je .done
    cmp al, 0x08
    je .backspace
    stosb
    jmp .read_char
.backspace:
    cmp di, line
    je .read_char
    dec di
    mov al, ' '
    mov ah, 0x0E
    int 0x10
    mov al, 0x08
    int 0x10
    jmp .read_char
.done:
    mov byte [di], 0
    mov si, newline
    call print_string
    ret

hello_msg db "Welcome to FDNIX 80286 shell!", 0x0D, 0x0A, 0
prompt db "> ",0
unknown_cmd db "Unknown command", 0x0D, 0x0A, 0
not_found_msg db "File not found", 0x0D, 0x0A, 0
disk_error_msg db "Disk access error", 0x0D, 0x0A, 0
directory_msg db "Cannot print directory", 0x0D, 0x0A, 0
newline db 0x0D,0x0A,0
line times MAX_LINE db 0
arg_buffer times MAX_LINE db 0
boot_drive db 0
drive_heads db 0
drive_sectors db 0
sectors_per_cylinder dw 0
superblock_buf times SB_SIZE db 0
inode_buf times INODE_SIZE db 0
block_buf times 512 db 0
