# --- 設定 ---
TARGET  = main

PREFIX=C:/WINAP/mc6809-toolchain-SNAPSHOT-20261213-windows-x86_64
BINPATH=$(PREFIX)/bin
#mc6809-toolchain-1.1.0-rc3-windows-x86_64/bin

CC      = $(BINPATH)/mc6809-clang
AS      = $(BINPATH)/mc6809-clang

#AS      = C:\MSYS64\USR\LOCAL\BIN\as6809


LD      = $(BINPATH)/mc6809-ld
OBJCOPY = $(BINPATH)/llvm-objcopy

CFLAGS  = -Os -c -fno-builtin-memcpy
LIBPATH=$(PREFIX)/lib/clang/24/lib\mc6809-unknown-unknown/

# 生成される中間ファイルなどをまとめて定義
OBJFILES = crt0.o $(TARGET).o snddrvfm.o song_test.o

# --- ルール ---

all: $(TARGET).d77

# 1. パターンルールによる簡略化
%.o: %.c
	$(CC) $(CFLAGS) $< -o $@

%.o: %.s
	$(AS) -c -v -o $@ $<
#	$(AS) -l -o $@ $<

# 2. ホストPC（gcc）用ビルドのルール
%.exe: %.c
	gcc $< -o $@

# 3. ipl.bin の生成ルール
ipl.bin: ipl.s
	$(AS) -c -o ipl.o $<
	$(LD)  --image-base=0 -Ttext=0x100 -o ipl.elf ipl.o
	$(OBJCOPY) -I elf -O binary ipl.elf $@

# 4. メインターゲット
$(TARGET).d77: $(OBJFILES) ipl.bin create.exe
	$(LD) -T link.ld  -L $(LIBPATH) -lclang_rt.builtins -o $(TARGET).elf $(OBJFILES) -Map=output.map
	$(OBJCOPY) -I elf -O binary $(TARGET).elf $(TARGET).bin
	./create.exe $(TARGET).d77 ipl.bin 1 $(TARGET).bin 2

# 依存関係
$(TARGET).o: $(TARGET).c
# common.h inkey.h ds1_grp.h font.h
crt0.o: crt0.s
snddrvfm.o : snddrvfm.s
song_test.o : song_test.c

clean:
	rm -f *.o *.bin *.d77 *.map *.s19 *.exe
