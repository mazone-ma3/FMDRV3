# --- 設定 ---
TARGET   = mainfm

PREFIX=C:/WINAP/LLVM-Z80-23.1.7-r1-Windows-X64
BINPATH=$(PREFIX)/bin/

CC       = $(BINPATH)clang
AS       = $(BINPATH)llvm-mc
LD       = $(BINPATH)ld.lld
OBJCOPY  = $(BINPATH)llvm-objcopy

# コンパイルオプション
CFLAGS   =  --target=z80 -Os

ASFLAGS  =  -filetype=obj -triple=z80

LIBPATH= $(PREFIX)/lib/z80/

# 中間ファイル
OBJS     = rom.o $(TARGET).o snddrvfm.o song_test.o keymsx.o


# --- ルール ---

all: $(TARGET).rom

# 1. パターンルール（.c から .o を作成）
%.o: %.c
	$(CC) $(CFLAGS) $< -o $@ -c
	$(CC) $(CFLAGS) $< -o $*.asm -S

%.o: %.s
	$(AS) $(ASFLAGS)  $< -o $@

# 2. ROM生成ルール
$(TARGET).rom: $(OBJS)
	$(LD) -T rom.ld $(LIBPATH)z80_rt.a $(OBJS) -o $(TARGET).elf -Map=output.map
	$(OBJCOPY) -O binary $(TARGET).elf $(TARGET).rom
	truncate -s 16384 $(TARGET).rom

# 依存関係
$(TARGET).o: $(TARGET).c
snddrvfm.o: snddrvfm.s PSGTONE.INC com.inc
#test.o: test.s PSGTONE.INC com.inc
song_test.o: song_test.c
rom.o : rom.s
keymsx.o : keymsx.c

clean:
	rm -f *.o *.rom *.com *.bin *.map *.ihx *.cas
