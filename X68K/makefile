# --- 設定 ---
TARGET      = main

BIN = C:\winap\m68k-xelf\bin
CC          = $(BIN)\m68k-xelf-gcc
AS          = $(BIN)\m68k-xelf-as

# X68000(68000)ターゲット、最適化、文字コード変換（SJIS出力）
CFLAGS      = -m68000 -Os -finput-charset=utf-8 -fexec-charset=cp932
# リンクオプション：0x6800番地開始、シンボル削除、数学ライブラリ
LDFLAGS     = -Ttext=0x6800 -s -lm

# 中間ファイル
XSPLIBFILES =  xsp2lib.o pcm8afnc.o
OBJS        = $(TARGET).o snddrv68.o song_test.o

# --- ルール ---

all: $(TARGET).xdf

# 1. パターンルール
%.o: %.c
	$(CC) $(CFLAGS) -S $< -o $*.asm
	$(CC) $(CFLAGS) -c $< -o $@

%.o: %.s
	$(AS) -o $@ $<

# 2. リンク工程
# 結合（フラットバイナリ生成）
$(TARGET).xdf: crt0.o $(OBJS) boot.bin
	$(BIN)\m68k-xelf-ld -T link.ld crt0.o $(OBJS) -o $(TARGET).bin -Map output.map
# ディスクイメージの作成
# ddを使う例 (1.2MBの空のイメージを作り、そこに流し込む)
	dd if=/dev/zero of=$(TARGET).xdf bs=1024 count=1232
	dd if=boot.bin of=$(TARGET).xdf bs=1024 conv=notrunc seek=0
	dd if=$(TARGET).bin of=$(TARGET).xdf bs=1024 conv=notrunc seek=1

#$(TARGET).X: $(OBJS)
#	$(CC) $(LDFLAGS) -o $@ $(OBJS)

# 3. (おまけ) .XやXSP対応にする場合(ソースの#define DEBUG2を外す)
x: $(OBJS)
	$(BIN)\$(CC) $(LDFLAGS) -o $(TARGET).X $(OBJS)

xsp:  $(OBJS)
	$(BIN)\$(CC) $(LDFLAGS) -o $(TARGET)_XSP.X $(OBJS) $(XSPLIBFILES)

# --- 依存関係 ---
$(TARGET).o: $(TARGET).c
# common.h inkey.h

snddrv68.o: snddrv68.s
# tone.h key68.h

song_test.o : song_test.c

crt0.o: crt0.s

boot.bin : boot_sector.s
# IPLローダーのビルド (フラットバイナリとして出力)
	$(BIN)\m68k-xelf-gcc -c boot_sector.s -o boot_sector.o
	$(BIN)\m68k-xelf-ld -Ttext=0x00E80000 --oformat binary boot_sector.o -o boot.bin

clean:
	rm -f $(OBJS) $(TARGET).X 
#$(TARGET).o crt0.o snddrv68.o song_test.o
