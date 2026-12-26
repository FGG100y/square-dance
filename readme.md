# square-dance

[![Vim 9.0、9.1、9.2 测试](https://github.com/FGG100y/square-dance/actions/workflows/vim.yml/badge.svg?branch=main)](https://github.com/FGG100y/square-dance/actions/workflows/vim.yml)

在 Vim 里用拼音首字母定位中文，保持英文输入状态就能修改眼前的字。继续输入可以逐步排除其他候选。候选直接在原文上高亮，按空格跳到选中片段的第一个字。

> [**v0.1.0 发布说明**](https://github.com/FGG100y/square-dance/releases/tag/v0.1.0) · 支持 Vim 9.0+，持续测试 Vim 9.0、9.1 和 9.2。

![按 Ctrl-S 输入 wdx，匹配从 8 处缩小到 1 处，按空格跳到“稳定性”](doc/demo/pinyin.gif)

## 安装

需要 Vim 9.0+ 和 UTF-8。插件自带拼音字典，日常使用无需 Python。当前支持普通模式下的简体中文和 ASCII 字母搜索，暂不支持 Neovim、从右向左显示的窗口或跨文件搜索。

以下方式任选一种。安装后重启 Vim，打开中文文档，在普通模式按 **Ctrl-S**，输入 `wd` 搜索“文档”，按空格确认或 Esc 取消。

### Vim 原生 package

在终端执行以下命令。Vim 会在启动时自动加载插件。

```sh
git clone https://github.com/FGG100y/square-dance.git ~/.vim/pack/vendor/start/square-dance
```

首次安装后，在 Vim 中执行 `:helptags ~/.vim/pack/vendor/start/square-dance/doc` 生成帮助索引。之后可用 `:help square-dance` 查看按键说明。

### vim-plug

在 vimrc 的 `plug#begin()` 和 `plug#end()` 之间添加以下配置，重新加载 vimrc 后执行 `:PlugInstall`。

```vim
Plug 'FGG100y/square-dance'
```

### 从已有仓库临时试用

在仓库根目录运行以下命令，将“文件名”替换为要编辑的文件。该命令只在本次 Vim 会话中加载插件。

```sh
vim -Nu NONE --cmd 'let &rtp = getcwd() . "," . &rtp' -c 'runtime plugin/square_dance.vim' 文件名
```

## 从想修改的字开始输入

假设光标在第三行的“请”上，你想改第一行的“定”。

```text
提高系统的稳定性。
网络不稳定时重试。
请检查配置。
```

按 **Ctrl-S → d → x → 空格**。两个字母分别对应“定”和“性”，所以光标落在“定”上。右边的“性”帮你排除了第二行的“定时”。

如果想跳到“稳”，就从 `w` 开始。下表用粗体表示高亮。

| 输入 | 第一行 | 第二行 |
|---|---|---|
| `w` | 提高系统的**稳**定性。 | **网**络不**稳**定时重试。 |
| `wd` | 提高系统的**稳定**性。 | 网络不**稳定**时重试。 |
| `wdx` | 提高系统的**稳定性**。 | 网络不稳定时重试。 |

输入 `wd` 时，离光标更近的第二行优先选中。按 Tab 可以改选第一行，也可以接着输入 `x` 缩小范围。只输入简拼时，即使候选只剩一处，也会等你按空格或回车，方便一口气打完。

## 候选多时，直接用相对行号

上面的例子里，第一行在光标上方两行。输入 **Ctrl-S → wd → 2k**，就能直接跳到第一行的“稳”。数字和 Vim 的 `relativenumber` 一致，哪怕中间有很多匹配也不用逐个按 Tab。

| 输入（按 Ctrl-S 后） | 目标 |
|---|---|
| `xt5k` | 上方第 5 行的“系统” |
| `sjk12j` | 下方第 12 行的“数据库” |
| `xt0` | 当前行的“系统” |

![输入 xt5k，从第 9 行跳到上方第 5 行的“系统”](doc/demo/relative.gif)

输入 `1` 时，上下第 1、10、11、12 等行的匹配仍会高亮。继续输入数字可缩小范围，按小写 `j` 向下或 `k` 向上指定确切行。单独的 `0` 选择当前行。只在输入正数后，`j` 和 `k` 才表示方向，所以 `sjk` 仍然可以搜索“数据库”。

- **指定行只有一处匹配**，立即跳转，无需再按空格。
- **同一行有多处匹配**，只高亮该行，从左边第一处开始。按 Tab 切换或继续输入简拼，再用空格或回车确认。
- **该行没有匹配**，保留输入。方向按反了可直接改按另一方向，数字输错了可退格修改。

自动折行的续行不增加行号，关闭的折叠计一行。未开启相对行号也能使用，插件会保留原来的行号设置。

## 目标在屏幕外

想读下一页，就按 **Ctrl-F**，按 **Ctrl-B** 翻回上一页。翻页会保留简拼，并高亮新页面里的匹配。

想直接找下一处“数据库”，可以输入 **Ctrl-S → sjk → Ctrl-N**。即使本屏没有匹配也能继续找。按 **Ctrl-P** 反向查找。看到目标后按空格确认，或按 **Esc** 回到开始搜索时的光标和视图。

![输入 sjk，按两次 Ctrl-N 查找“数据库”，按 Ctrl-P 回看上一处，按 Esc 恢复原视图](doc/demo/navigation.gif)

- Tab 只在本屏循环。Ctrl-N/P 从选中项按文档顺序查找，本屏没有选中项时从光标开始。到达文件边界时遵循 Vim 的 `wrapscan` 设置。
- 翻页或成功跨屏后，上一屏的行号限定会清除。可以继续输入简拼、退格、切换候选或用新视图的相对行号选位。命令行里的数量只统计当前候选。
- Ctrl-U 只清空查询，停留在当前页。只有确认才会结束搜索并保留跳转位置。

## 按键

在普通模式按 `<C-s>` 开始。命令行中的 `简拼  wd_  1/2` 表示当前选中两个候选中的第一个。

| 按键 | 作用 |
|---|---|
| `a-z`、`A-Z` | 追加字母，忽略大小写 |
| `Tab` / `Shift-Tab` | 在本屏循环选择下一个或上一个候选 |
| `Ctrl-F` / `Ctrl-B` | 保留简拼，向下 / 向上翻页 |
| `Ctrl-N` / `Ctrl-P` | 在当前文件中找下一处 / 上一处匹配 |
| 空格 / 回车 | 跳到当前匹配的第一个字符 |
| 正整数 + `j` / `k`，或 `0` | 有候选时按相对行号定位 |
| 退格 / `Ctrl-H` | 撤回最后一个字母、方向或数字，恢复上一轮选择 |
| `Ctrl-U` | 清空查询，继续搜索 |
| `Esc` / `Ctrl-C` | 取消，恢复最初的光标和视图 |

等待方向时，空格、回车和 Tab 不会提交或切换。没有匹配时保留输入，按退格修改即可。空查询和零匹配时，确认键不会退出或移动光标。

## 怎样匹配

- 一个字母对应一个连续的汉字或 ASCII 字母。输入 `zw` 找“中文”，`pzwj` 找“配置文件”，`vimbj` 找“Vim编辑”。zh、ch、sh 分别取 z、c、s。
- 可以跨词，例如 `gx` 命中“提高系统”中的“高系”。空格、数字、标点、字典外字符和实际换行会中断匹配。
- 默认取常用读音，只有[白名单](scripts/polyphones.txt)里的字补充其他首字母。“格修”只匹配 `gx`，不会被 `lx` 或 `hx` 命中。“行”可用 `h` 或 `x` 找到，插件不根据上下文猜读音。
- 本屏只高亮完整可见的片段。同一行自动折行后仍可匹配。关闭的折叠和受文字隐藏影响而无法准确定位的行会跳过，后者会有提示。
- 启动时光标所在字符不作为起点。本屏候选先按与光标相差的屏幕行数排序，再比较列差，等距时优先选光标之后的候选。Tab 切换时光标留在原位。

## 快捷键与高亮配置

已有的 `<C-s>` 映射会保留。如果终端截获 Ctrl-S，或你习惯其他按键，可在 vimrc 中预先指定入口。插件检测到自定义入口后会跳过默认映射。

```vim
nmap <silent> <Leader>s <Plug>(SquareDanceEnter)
```

普通候选默认使用 `IncSearch`，当前选中项使用 `Search`。按 Tab 时，`Search` 高亮随选择移动。具体颜色由 Vim 配色方案决定，可在加载配色后修改以下链接。

```vim
highlight! link SquareDanceMatch IncSearch
highlight! link SquareDanceCurrent Search
```

## 开发资料

[设计文档](design.md) 定义交互与边界，[实施方案](implementation.md) 说明匹配算法、字典构建及测试计划。拼音数据取自 [pinyin-data](https://github.com/mozillazg/pinyin-data)，上游版本、文件校验值和许可见 [data/NOTICE](data/NOTICE)。

补充常用读音时，在 `scripts/polyphones.txt` 中按 `行 háng 银行` 的格式添加一行。只有首字母不同的读音才需要补充。修改后重新生成字典，重启 Vim 以加载新数据。

[GitHub Actions](.github/workflows/vim.yml) 在推送和 Pull Request 时分别构建 Vim 9.0.0000、9.1.0000、9.2.0000，运行单元测试和终端集成测试，也可在 Actions 页面手动触发。

在仓库根目录执行 `test/run.sh`，可用当前环境的 Vim 运行同一套测试。集成测试使用 Linux 的 `script` 和 `timeout` 创建固定大小的终端。仅重建字典时需要 Python 3.8+，请使用 NOTICE 指定提交的本地 pinyin-data 仓库。

```sh
python3 scripts/gen_pinyin.py /path/to/pinyin-data
python3 scripts/gen_pinyin.py /path/to/pinyin-data --check
```

## 许可证

本项目采用 [MIT 许可证](LICENSE)。拼音数据的上游版权声明和许可条款见 [data/NOTICE](data/NOTICE)。
