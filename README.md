# FMDRV3
FMサウンドドライバ PC-9801 X68000 FM TOWNS MSX PC-8801 X1 FM77AV

Gemini/Grok(一部)/Google AI検索と作成した1/60s前提のサウンドドライバです。 開発中です。BASICやOSからの起動では無くイメージへの直接組み込みを想定しています。簡単な機能のみです。実機での動作は未保証です。旧FMDRV2(FM2)リポジトリ等との互換性はありません。PSG2リポジトリの姉妹版です。MMLコンバータは当面そちらの物を使います。

License: MIT-0（表記不要・改造自由の叩き台）

・[PC-9801](PC98)(8086) gcc-ia16使用

・[X68000](X68K)(68000) elf2x68k使用

・[TOWNS16](TOWNS16)(80386-16bit) gcc-16使用

・[TOWNS32](TOWNS32)(80386-32bit) djgpp + TOWNS-gcc クロス開発環境使用 (C言語)

・[MSX](MSX)(Z80) llvm-z80使用

・[PC-8801](PC88)(Z80) llvm-z80使用

・[X1](X1)(Z80) llvm-z80使用

・[FM77AV](FM77AV)(6809) llvm-mc6809使用

仕様・構想については[spec.txt](spec.txt)を参照してください。
