# kpse-server

Lua以外のプログラムのためにLuaTeXのkpseライブラリの機能を公開するJSON-RPC 2.0サーバー

texluaコマンドで実行し標準入出力（stdio）経由で通信し、KpathseaのないプログラムからKpathseaの機能を利用可能にする。

## 要件

TeX Liveがインストールされtexluaが使用できること。

## 使用方法

texluaコマンドを使用してでサーバーを実行する。

```sh
texlua kpse-server.lua
```

オプションで `-progname` を指定することができる。

```sh
texlua kpse-server.lua -progname=latex
```

サーバーは標準入力からJSON-RPC要求を読み取り、標準出力に応答を書き込む。

## プロトコル

標準入出力で[JSON-RPC 2.0](https://www.jsonrpc.org/specification)を利用する。

各メッセージは単一行のJSONとしてエンコードする。要求を標準入力に送信し、応答を標準出力から受信する。

注：このプロトコルは[MCP（Model Context Protocol）](https://modelcontextprotocol.io/)のstdio Transportと類似しているが、kpse-serverはMCPサーバーではない。

## メソッド

### `find_file`

```
<string> f = kpse.find_file(<string> filename)
<string> f = kpse.find_file(<string> filename, <string> ftype)
<string> f = kpse.find_file(<string> filename, <string> ftype, <boolean> mustexist)
<string> f = kpse.find_file(<string> filename, <string> ftype, <number> dpi)
```

要求例：

```json
// <string> f = kpse.find_file(<string> filename)
{"jsonrpc":"2.0","method":"find_file","params":"article.cls","id":1}
{"jsonrpc":"2.0","method":"find_file","params":{"filename":"article.cls"},"id":1}
{"jsonrpc":"2.0","method":"find_file","params":["article.cls"],"id":1}
// <string> f = kpse.find_file(<string> filename, <string> ftype)
{"jsonrpc":"2.0","method":"find_file","params":{"filename":"article.cls","ftype":"tex"},"id":1}
{"jsonrpc":"2.0","method":"find_file","params":["article.cls","tex"],"id":1}
// <string> f = kpse.find_file(<string> filename, <string> ftype, <boolean> mustexist)
{"jsonrpc":"2.0","method":"find_file","params":{"filename":"article.cls","ftype":"tex","mustexist":true},"id":1}
{"jsonrpc":"2.0","method":"find_file","params":["article.cls","tex",true],"id":1}
// <string> f = kpse.find_file(<string> filename, <string> ftype, <number> dpi)
{"jsonrpc":"2.0","method":"find_file","params":{"filename":"article.cls","ftype":"tex","dpi":600},"id":1}
{"jsonrpc":"2.0","method":"find_file","params":["article.cls","tex",600],"id":1}
```

応答例：

```json
// found
{"jsonrpc":"2.0","result":"c:/texlive/2026/texmf-dist/tex/latex/base/article.cls","id":1}
// not found
{"jsonrpc":"2.0","result":null,"id":1}
```

### `lookup`

```
<string> f, ... = kpse.lookup(<string> filename, <table> options)
```

要求例：

```json
{"jsonrpc":"2.0","method":"lookup","params":{"filename":"article.cls","options":{"format":"tex","all":true}},"id":2}
{"jsonrpc":"2.0","method":"lookup","params":["article.cls",{"format":"tex","all":true}],"id":2}
```

応答例：

```json
// found
{"jsonrpc":"2.0","result":["c:/texlive/2026/texmf-dist/tex/latex/base/article.cls","c:/texlive/2026/texmf-dist/tex/latex-dev/base/article.cls"],"id":2}
// not found
{"jsonrpc":"2.0","result":[],"id":2}
```

### `expand_path`, `expand_var`, `expand_braces`

```
<string> r = kpse.expand_path(<string> s)
<string> r = kpse.expand_var(<string> s)
<string> r = kpse.expand_braces(<string> s)
```

要求例：

```json
{"jsonrpc":"2.0","method":"expand_path","params":"$TEXMFCNF","id":3}
{"jsonrpc":"2.0","method":"expand_var","params":"$TEXMFCNF","id":3}
{"jsonrpc":"2.0","method":"expand_braces","params":"$TEXMFCNF","id":3}
```

応答例：

```json
{"jsonrpc":"2.0","result":"c:/texlive/2026/bin/windows;c:/texlive/2026/bin;c:/texlive/texmf-local/web2c;c:/texlive/2026;c:/texlive/2026/texmf-dist/web2c","id":3}
```

### `in_name_ok`, `in_name_ok_silent_extended`, `out_name_ok`, `out_name_ok_silent_extended`

```
<boolean> r = kpse.in_name_ok(<string> fname)
<boolean> r = kpse.in_name_ok_silent_extended(<string> fname)
<boolean> r = kpse.out_name_ok(<string> fname)
<boolean> r = kpse.out_name_ok_silent_extended(<string> fname)
```

要求例：

```json
{"jsonrpc":"2.0","method":"in_name_ok","params":{"fname":"article.cls"},"id":4}
{"jsonrpc":"2.0","method":"in_name_ok_silent_extended","params":{"fname":"article.cls"},"id":4}
{"jsonrpc":"2.0","method":"out_name_ok","params":{"fname":"output.tex"},"id":4}
{"jsonrpc":"2.0","method":"out_name_ok_silent_extended","params":{"fname":"output.tex"},"id":4}
```

応答例：

```json
{"jsonrpc":"2.0","result":true,"id":4}
```

### `show_path`

```
<string> r = kpse.show_path(<string> ftype)
```

要求例：

```json
{"jsonrpc":"2.0","method":"show_path","params":{"ftype":"ls-R"},"id":5}
```

応答例：

```json
{"jsonrpc":"2.0","result":"C:/texlive/texmf-local;C:/texlive/2026/texmf-config;C:/texlive/2026/texmf-var;C:/texlive/2026/texmf-dist","id":5}
```

### `var_value`

```
<string> r = kpse.var_value(<string> s)
```

要求例：

```json
{"jsonrpc":"2.0","method":"var_value","params":"shell_escape","id":6}
```

応答例：

```json
{"jsonrpc":"2.0","result":"p","id":6}
```

### `version`

```
<string> r = kpse.version()
```

要求例：

```json
{"jsonrpc":"2.0","method":"version","id":7}
```

応答例：

```json
{"jsonrpc":"2.0","result":"kpathsea version 6.4.2","id":7}
```

## 制限事項

JSON-RPCのバッチリクエストには対応していません。

## ライセンス

[MITライセンス](LICENSE)の下で配布される。

---
https://github.com/h20y6m/kpse-server
