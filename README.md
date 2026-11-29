# Pure Intonation

こちらから利用できます↓
https://proof-ninja.github.io/pure-intonation/

- ブラウザだけで動く、ハーモニーディレクター風の鍵盤アプリです。
- 純正律の和音の響きを、子どもでも鍵盤を押すだけで体験できます。
- OCaml で書き、js_of_ocaml で JavaScript として動かします。

## 平均律のしくみ

```math
\begin{eqnarray}
f_E(69) &=& 440 \\
f_E(n+1) &=& f_E(n) \cdot 2^{\frac{1}{12}}
\end{eqnarray}
```
* $f_E(n)$ は半音階の $n$ 番目の音の周波数[Hz]とします。
* $n$はMIDI ノート番号を想定します。
* $f_E(69)$ は A4（基準のラ）の周波数です。


## 純正律のしくみ

```math
\begin{eqnarray}
f_P(r) &=& f_E(r)\\
f_P(r+i) &=& R_i \cdot f_P(r)
\end{eqnarray}
```
* $r$ は根音の MIDI ノート番号です。
* $r+i$ 番目の周波数を決めるための比率 $R_i$ は次の表で定める有理数です。

|音名(根音がドの場合)|        |比率                           |
|-----|--------|-------------------------------|
|ド   | $R_0$  | $\displaystyle \frac{1}{1}$   |
|ド#  |$R_1$   | $\displaystyle \frac{25}{24}$ |
|レ   |$R_2$   | $\displaystyle \frac{9}{8}$   |
|ミ♭  |$R_3$   | $\displaystyle \frac{6}{5}$   |
|ミ   |$R_4$   | $\displaystyle \frac{5}{4}$   |
|ファ |$R_5$   | $\displaystyle \frac{4}{3}$   |
|ファ#|$R_6$   | $\displaystyle \frac{25}{18}$ |
|ソ   |$R_7$   | $\displaystyle \frac{3}{2}$   |
|ラ♭  |$R_8$   | $\displaystyle \frac{25}{16}$ |
|ラ   |$R_9$   | $\displaystyle \frac{5}{3}$   |
|シ♭  |$R_{10}$| $\displaystyle \frac{9}{5}$   |
|シ   |$R_{11}$| $\displaystyle \frac{15}{8}$  |
|ド   |$R_{12}$| $\displaystyle \frac{2}{1}$   |
