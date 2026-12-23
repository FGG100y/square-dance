# square-dance 设计文档

## 1. 设计目的

### 1.1 现状与问题

本插件的首要场景是**简体中文文档**：约 95% 以上是汉字，英文单词/标识符只是零散出现。在这种文档里，用户最自然的跳转锚点是"某个中文字（用它的拼音首字母描述）"，"某个英文字符"是同一机制下的附带场景。调研到的现有方案（vim-easymotion-chs、vim-easymotion-zh、hop.nvim 的 zh_sc 扩展、flash-zh.nvim 等）主要解决了"按拼音首字母识别汉字"这半边问题，但选位交互大多沿用字母标签体系：当一屏内出现多个同首字母的目标时，用户要么学习双拼韵母键位，要么退化为 n/N 顺序浏览。调研范围内没有发现一个现成方案回应第二个诉求：**用与光标的相对位置来选位**。

readme.md 定义的交互正是针对这个空白：按 `<C-s>` 后输入一个字符（如 `t`），所有英文 `t` 与拼音首字母为 `t` 的汉字会被一个数字覆盖（目标字符在会话期间隐藏），数字表示该方向上从光标数起的第几个目标；方向沿用 Vim 的 `j`（向后）/`k`（向前），输入"数字 + j/k"完成跳转。这套交互的心智和 Vim 自带的 `relativenumber` 一致：屏幕上只有数字，方向由你按的运动键给出。差别在于 `relativenumber` 标注的是行，本插件标注的是目标字符，数字是"该方向上的第 n 个命中目标"，不是行数或字符距离。

### 1.2 目标与边界

本设计的目标是：定义一个独立"按拼音首字母/字符跳转"插件的完整实现方案。readme.md 给出用户向的交互语义，本文给出实现所需的确定性细节——编号、输入语法、覆盖式渲染、可见范围、距离定义；两者冲突时以本文为准。

第一版只做简体中文：拼音字表取《通用规范汉字表》（简体）；繁体中文需要另一份字表，留给后续版本，不进入第一版范围。

由此，设计的优先级是：汉字目标的密度、2 格宽度、两位数字标签是主路径；英文目标是同一机制下的附带能力，"1 格字符 + 两位数字"的位移例外不是需要优化的场景——中文文档里英文目标很少，而且这个例外只发生在英文目标的名次 ≥10 时。

不做的事（边界）：

- 不支持单字符匹配之外的搜索粒度（多字符连续输入、按词首音跳转），留给后续版本；
- 不支持双拼/五笔输入码，但拼音字典采用独立数据文件，使它们成为纯粹的"换字典"问题；
- 不覆盖命令化入口、operator-pending、可视模式——它们是交互包装，不影响核心逻辑；
- 不以改造 EasyMotion 等现有插件的方式实现——补丁路线受制于对方不稳定接口，而标签体系正是本插件要替换的部分；
- 第一版不支持 buffer 范围扫描；标签只对当前窗口的屏幕可见区生成，原因见 2.2 与 2.6；
- 第一版不支持 Neovim；编辑器相关接口隔离在 collect/render 内，为后续 Lua 移植留边界；
- 第一版不支持 `rightleft`；会话期间会临时接管 `conceallevel`/`concealcursor`（见 2.4），窗口里其他 conceal 在回合内会被完全隐藏，回合结束后恢复；
- 第一版只做简体中文（《通用规范汉字表》）；繁体中文不在第一版范围，后续换字表即可。

本设计基于 2026-11-05 的空插件仓库，需求输入只有 readme.md 与两份已废弃的 Python 草稿；草稿在调研阶段已确认存在路线级问题（整 buffer 正则、位置单位混用、直接改写 buffer），本设计不基于它们。

### 1.3 已确认的设计决策

讨论中已经定下的、会影响实现方向的决策如下。它们不是待确认的假设；如果后续推翻，影响范围见表。

| # | 决策点 | 结论 | 推翻的代价 |
|---|--------|------|------------|
| D1 | 编号 | 前后各一套 `1..N`，屏幕上只显示数字，不显示方向后缀 | 只影响编号与标签 |
| D2 | 渲染 | `matchaddpos('Conceal')` 隐藏目标字符，等宽数字 text prop 覆盖在原位 | 替换 render 层；状态机/输入环不变 |
| D3 | 距离 | 可见集合内按阅读序（行、字节列）排序；向前方向反向 | 只影响 collect 的排序 |
| D4 | 可见区 | 严格窗口屏幕可见区（`screenpos()` + `w0..w$`），在渲染前判定 | 替换 collect 的可见性判断 |
| D5 | 输入 | `[count](j\|k)`，空 count 隐含 1；不再使用 `<CR>` | 替换输入环 |
| D6 | 上限 | 每方向默认 99，`g:square_dance_max_targets` 只可调小（夹在 1..99）；99 是两位数标签能放进 2 格汉字的上限，也是产品确认的固定上限 | 只影响标签生成与截断 |
| D7 | 多窗口 | 所有显示该 buffer 的窗口都同步 conceal 并显示标签；编号按当前窗口光标算 | 若改为窗口级方案，需换渲染机制 |
| D8 | 匹配 | 英文忽略大小写（可配置），中文按拼音首字母；ASCII 可打印字符为输入 | 只影响 collect 的匹配条件 |
| D9 | 版本 | Vim 9.0.0132+，需 `+textprop`、`+conceal`；Neovim 后续 | 若降版本，需换渲染/输入接口 |
| D10 | 数据 | pinyin-data 固定 commit：`kMandarin_8105.txt` 简体字表 + 合并 `pinyin.txt` 读音，构建常用字字典 | 只影响数据文件与构建脚本 |
| D11 | 方向 | `j` 向后，`k` 向前，与 Vim 的 j/k 同义；方向不写进标签 | 只影响输入环 |
| D12 | 高亮 | 标签按方向分两个高亮组，默认从 `LineNr`/`CursorLineNr` 派生 | 只影响高亮 |

其中 D2 选择覆盖式渲染：数字直接覆盖目标字符，字符在会话期间不可见。2.4 会说明为什么不用 above 虚拟文字（挤占屏幕行，实测 13 行可见区渲染后只剩 6 行）、不用内联前插（推移文本，标签会留在 wrap 边界）、也不改写 buffer（污染 undo）；覆盖式渲染让数字落在原字符的显示格里，不移动文本，也不碰 buffer。

## 2. 设计逻辑

### 2.1 总体视图：一次跳转回合

整个插件的活动范围是一次"跳转回合"（session）。用户按 `<C-s>` 开启回合，回合内经历"读目标字符 → 收集并标注 → 读标签与方向"三个阶段，直到完成跳转或被取消；回合结束时屏幕恢复原状（字符重新可见）。

这里不使用字面的 Vim 命令行模式，而是用一个独占键盘读取循环（`getcharstr()`）实现回合，同时在命令行回显当前输入。原因是数字（count）需要逐键累积：`input()` 只在回车后返回整串，无法区分 `1` 是已输完的 count、还是 `12` 的开头，也无法在数字输完前接住 `j`/`k`。

把回合放进状态机，是为了让每个输入事件都有定义的反应，避免"某个键在某个状态下行为随意解释"。

```mermaid
stateDiagram-v2
    [*] --> Idle: 插件加载
    Idle --> ReadingKey: Ctrl-S
    ReadingKey --> ReadingKey: 非法键（提示并忽略）
    ReadingKey --> Annotated: 合法字符且存在可见目标
    ReadingKey --> Idle: Esc / Ctrl-C / 无匹配（提示后结束）
    Annotated --> Annotated: 数字键（count 累积，等待续按）
    Annotated --> Annotated: 非法键（提示并丢弃最后一键）
    Annotated --> Annotated: j/k 没有对应目标（提示并丢弃该键）
    Annotated --> Annotated: 非空 count 时按 Esc（清空 count）
    Annotated --> Jumping: j/k 且目标存在
    Annotated --> Idle: 空 count 时按 Esc
    Annotated --> Idle: Ctrl-C（任意时刻）
    Jumping --> Idle: 光标置于目标并清理
```

状态机同时回答 readme 未覆盖的两个交互问题：

- **回退**：输入不再是合法编号时（如 count 为 `2` 又按了 `x`），不结束回合，提示后丢弃最后一键重新等待——按错是常态，直接终止回合代价太高；
- **退出**：`Esc` 在 ReadingKey 中退出回合；在 Annotated 中 count 非空时只清空、count 为空时才退出，避免用户想"改一个数字重选"时误杀整个回合。`Ctrl-C` 在任何状态都直接取消；`finally` 保证渲染句柄被清理。

命令行回显至少显示搜索键与当前 count，例如 `square-dance [t]: 3_`；非法输入、无匹配、目标数超过上限也都在这里提示。回合的实际状态（当前 count、候选目标、渲染句柄）放在一个 Session 结构中，见第 3 节。`start()` 发现已有活跃 Session 时直接返回；正常路径下 `getcharstr()` 会吞掉按键，但保护仍然保留。

### 2.2 视图一：可见区、阅读序与双向编号

编号方式是本节的核心：先定义"哪些字符参与"和"顺序是什么"，再给出编号规则。

**可见区**。目标只从当前窗口真正显示出来的字符中选择。判定用 `screenpos(winid, lnum, col)`：返回 `row/col` 为零表示不可见；`wrap` 的续行、`nowrap` + 水平滚动的可见列都按实际显示计算；折叠行用 `foldclosed()` 剔除；扫描范围是 `line('w0')..line('w$')`。可见性必须在**渲染前**判定：此时还没有 conceal 和标签，`screenpos()` 返回的是字符的真实屏幕位置。覆盖式渲染不移动文本（见 2.4），所以这个判定在渲染后仍然成立，不需要再复检。

**阅读序**。在可见集合内，字符按 buffer 位置 `(lnum, col)` 排序；这与屏幕上的阅读顺序一致：同一行从左到右，换行后从下一行继续。光标的位置是 `(line('.'), col('.'))`；目标位置大于光标位置为"向后"（按 `j`），小于为"向前"（按 `k`）。同一方向内不再定义数值距离，序号就是阅读序中的位置——这避免了"长行把下一行目标推得很远"的度量争议，也与 relativenumber 的"相对序号"直觉一致。

**目标**。可见字符中，英文字符按 `char == 输入键` 命中（D8：默认忽略大小写）；汉字按拼音首字母等于输入键命中。光标正踩着的字符剔除：跳向自身没有意义。折叠行、不可见字符、光标自身都不进入候选集。

**编号**。把向后目标按阅读序升序排列，依次编号 `1..N`；把向前目标按阅读序降序排列（离光标最近的排第一），依次编号 `1..N`。两个方向各自从 1 开始，互不共享编号，屏幕上只显示数字。方向不编码在标签里：按 `nj` 取向后第 n 个，按 `nk` 取向前第 n 个，空 count 表示 1。因此同一个数字可能在屏幕上出现两次（光标前后各一次），这与 relativenumber 里光标上下各有一个 `1` 是同一回事。

readme 的示例（光标在第一个"看"上，输入 `t`）：

```
今天顺便出门，看看外头的天气。          ← 原文本
今 1顺便出门，看看外 1的 2气。          ← 会话中：目标字符被数字覆盖
              ^ 光标
```

汉字占两个显示格，数字只有一位时在格内右对齐、前补一个空格，所以渲染后的行宽和原行相同，光标位置不变。左边 `1` 是光标前的"天"（向前最近，按 `1k` 或 `k`）；右边 `1` 是"头"（向后第 1 个，按 `1j` 或 `j`）；`2` 是光标的第二个"天"（向后第 2 个，按 `2j`）。

每方向最多保留 `g:square_dance_max_targets`（默认 99，只可调小，取值 1..99）个目标，按阅读序取最近的；超出部分不标注。中文文档里常用首字母（`s`、`z`、`y`、`j` 等）一屏就可能出现几十个目标，99 不是随手选的：两位数标签正好占满 2 格汉字，超过 99 就要三位数字，既增加按键成本，也放不进一个汉字的格子。99 是产品确认的固定上限，不因窗口大小提高。因此常用首字母命中超过 99 时，按阅读序保留最近的 99 个、其余不标注，这是中文文档下的正常截断，不是异常；需要更远的目标时，先取消回合、把光标移近再发起。

数字的语义是"该方向第 n 个命中目标"，不是 Vim motion 的行数或字符距离：`3j` 可能只移动几个字符，也可能跨很多行。help 与 readme 都要写清这一点，否则用户会按 relativenumber 的 `3j` 直觉去理解。

### 2.3 视图二：标签输入环

标签集合是纯数字 `1..N`（每个方向一套）；方向由后面的 `j`/`k` 给出。输入语法与 Vim 的 count 一致：

```
[count] (j|k)
```

`count` 为空表示 1；`j` 向后，`k` 向前。规则只有五条：

1. 数字键把 count 累积起来（`1`、`12`），此时总是"还没输完"，继续等待；
2. `j`/`k` 是终止键：用当前 count（空则为 1）在该方向取第 n 个目标；
3. 该方向没有第 n 个目标 → 提示"没有第 n 个"，丢弃这个方向键，保留 count（用户可以改按另一个方向，或按 Esc 重来）；
4. 非法键（非数字、非 `j`/`k`、`<CR>`、前导 `0`、超过 99）→ 提示并丢弃最后一键；
5. `Esc`：count 非空则清空，count 为空则退出；`Ctrl-C` 在任何时刻取消。

规则 2 与规则 4 的边界是"编号是否存在"：`3j` 在向后只有 2 个目标时不是非法输入，而是"没有这个编号"，保留 count 让用户重选方向。具体输入序列如下：

| 输入 | 结果 |
|------|------|
| `j` / `k` | 跳到最近的后/前目标（count=1） |
| `1j` / `1k` | 向后/向前第 1 个 |
| `3j` | 向后第 3 个 |
| `12k` | 向前第 12 个 |
| `2` | 合法 count 前缀，继续等待 `j`/`k` 或下一位数字 |
| `2x` | 丢弃 `x`，回到 count=2 |
| `0` 开头 | 非法，丢弃 `0` |
| `j`（向后无目标） | 提示，丢弃 `j`，回到空 count |
| `3j`（向后只有 2 个） | 提示，丢弃 `j`，保留 count=3 |

这里没有"标签既是完整编号又是别人前缀"的问题：数字只是 count 的前缀，`j`/`k` 是唯一的终止键，`<CR>` 不再需要。两个方向的最近目标都是 1 键可达（`j`/`k`），其余是 2 键（`3j`），与 Vim 的 `<count>j` 一致。

`Esc` 的分层与状态机一致：Annotated 中 count 非空按 `Esc` 只清空；空 count 再按 `Esc` 才退出。`Ctrl-C` 直接取消。搜索键本身可以是 `j` 或 `k`：目标读取与编号输入是两个阶段，不会冲突。

### 2.4 视图三：覆盖式标注

readme 描述的观感是 EasyMotion 那种"数字就在字符上"。EasyMotion 的实现是**临时改写 buffer**：`s:PromptUser()` 把每个目标字符替换成 marker 字符（用空格补足 `strdisplaywidth()` 差值），写进 buffer，`finally` 再恢复，同时保存/恢复 undo 树。这是被否决的方案——代价是 undo 污染和 linter 触发（issue #402）。

覆盖式渲染不碰 buffer，改用 Vim 的 conceal：

- `matchaddpos('Conceal', [[lnum, col, len], ...])` 把目标字符藏起来（窗口级），**不传** `{'conceal': ...}` 自定义 cchar；`conceallevel=2` 时无 cchar 的隐藏是零宽的；
- 数字用 text prop 放在原字符的列上，宽度补齐到目标字符的显示宽度（汉字 2 格：一位数右对齐补一个前导空格，两位数正好占满）；
- 结果：数字落在目标字符原来的格子里，行宽不变（1 格宽字符遇到两位数字时是唯一例外，见下），wrap 边界不会把数字和目标分开。

五种候选的对比如下：

| 方案 | 行为 | 结论 |
|------|------|------|
| 临时改写 buffer | 标签写进文本，跳转后恢复；EasyMotion 的做法，需保存 undo、触发 linter | 否决 |
| popup 悬浮 | 不推挤文本，但会遮住上一行文字；滚动后需要重定位 | 否决 |
| `text_align: 'above'` 虚拟文字 | 每行标签多占一个屏幕行；实测 13 行可见区渲染后只剩 6 行 | 否决 |
| 内联插在字符前 | 不增加行高，但向右推移 1–2 格；wrap 边界会把标签留在上一行，需要复检 | 否决 |
| 覆盖：conceal 隐藏 + 等宽数字 text prop | 数字落在目标字符的显示格里；不碰 buffer；除"1 格字符 + 两位数字"外不位移 | 采用 |

实现约束如下：

- 建两个文本属性类型 `square_dance_label_backward` / `square_dance_label_forward`（都带 `text`，分别指向两个方向的高亮组）；目标字符被 conceal 隐藏，不再需要单独的 `sd_target` 高亮，也消除了"标签数字与目标数字并排"的混淆。
- 标签文本 = 右对齐到目标字符显示宽度的数字：宽度 2、数字 `1` 时为 `" 1"`，数字 `10` 时为 `"10"`；宽度 1、数字 `1` 时为 `"1"`。补前导空格而不是尾随空格，数字的右缘对齐目标字符的右缘，观感接近 relativenumber 的数字列。文字用 `prop_add(lnum, col, {'type': type, 'text': text})` 放在目标字符的字节列上（`type` 按方向取上述两个类型之一），Vim 把 `text` 显示在该字符之前；字符本身已被 conceal 成零宽，所以文本正好占住它原来的格子。
- conceal 用 `matchaddpos('Conceal', positions, 10, -1)`，`positions` 是 `[lnum, col, len]`（`len` 是目标字符的字节数）；一次调用可以传全部位置。
- `conceallevel` 与 `concealcursor` 是窗口局部选项，必须临时改动并恢复：`conceallevel=2`（完全隐藏），`concealcursor` 里加入 `n`（否则光标所在行上的目标不会被隐藏）。回合结束/取消时在 `finally` 里恢复每个窗口的原值。
- 同一 buffer 的 split 必须同步处理：text prop 是 buffer 级的，会在所有显示该 buffer 的窗口出现；conceal 是窗口级的，所以要对 `win_findbuf(bufnr)` 返回的每个窗口都加一份 match 并设置这两个选项。只处理当前窗口的话，另一个窗口会看到"字符 + 前面的数字"（实测）。
- 清理：按窗口 `matchdelete()`，按渲染句柄里的 prop id 删标签，恢复 `conceallevel`/`concealcursor`；`try/finally` 保证异常路径也不残留。`prop_add()` 对带 `text` 的 prop 自动分配负 id，按返回值删除即可。
- `conceallevel=2` 会让窗口里**所有**被 conceal 的文本完全隐藏（markdown 链接、LaTeX 等），这就是 1.2 里声明的会话期副作用；回合很短且是模态的，结束后恢复原值。
- 标签高亮分方向：`SquareDanceLabelBackward` 默认从 `LineNr` 派生，`SquareDanceLabelForward` 默认从 `CursorLineNr` 派生。数字不显示方向后缀后，颜色是唯一的方向线索；两者都来自 relativenumber 的色系，用户可覆盖。
- 宽度守恒的例外：1 格宽的目标（ASCII 字母）遇到两位数字标签（某方向超过 9 个目标）时，标签比字符宽 1 格，会把该行后续文本右移 1 格。汉字不受影响。设计接受这个代价，不做渲染后复检/重编号。

因为覆盖式渲染在绝大多数情况下不改变行宽，2.2 的可见集在渲染后依然有效，不需要"渲染后用 `screenpos()` 重新校验、丢弃移出屏幕的目标、两轮重编号"的循环，也就不存在"编号改变标签宽度、标签宽度改变可见集"的不动点问题。

### 2.5 视图四：拼音匹配与编辑器隔离

"输入 `t` 命中所有拼音首字母为 `t` 的汉字"依赖一张静态字典。自由度不在算法而在数据：多音字（长/重/乐）需要挂到每个首字母下；字典体积决定加载开销；数据来源需要可信。

设计约定：

- 字典在**构建期**从 pinyin-data（mozillazg/pinyin-data）预生成，固定上游 commit，存为 Vimscript 字典文件 `data/pinyin.vim`，形式为 `首字母 → 汉字串`；
- 生成脚本 `scripts/gen_pinyin.py` 是仓库交付物，输出文件头部保留上游许可证与来源说明；
- 按常用字表入库：第一版固定简体，字表取 `kMandarin_8105.txt`（《通用规范汉字表》），读音取合并后的 `pinyin.txt`（逗号分隔的多读音都会进入对应首字母），生僻字由用户扩充字典，匹配逻辑不感知差异；繁体中文不在第一版范围，后续用另一份字表替换（生成脚本的 `--charset` 已预留）；
- 多音字天然出现在每个相关首字母下，匹配代码无需分支；
- 首次使用时懒加载并缓存到进程内存，后续回合直接复用。

输入键只有一个字母，所以拼音首字母把 `z`/`zh`、`c`/`ch`、`s`/`sh` 合并到同一组；在中文文档里这会让 `s`、`z`、`c` 等键的候选明显变密，这是 2.2 的 99 上限与两位数字标签要面对的主要压力。

匹配规则：输入键是单个 ASCII 可打印非空白字符（`0x21..0x7E`）。若输入键是字母，英文字符按 `g:square_dance_ignorecase` 比较（默认 1），汉字按拼音首字母匹配（忽略大小写时先把键转小写；拼音首字母以小写存储，关闭 ignorecase 时大写键不命中汉字）；若输入键是数字或标点，只匹配完全相同的 ASCII 字符，不做拼音匹配。中文或其他多字节输入在第一版提示非法，不静默忽略。

编辑器隔离的边界是：编号、输入环、拼音匹配三个视图与编辑器无关，只在两处接触编辑器 API——**可见区收集**（`screenpos()`、`foldclosed()`、buffer 文本）和**标注渲染**（text prop + conceal + `conceallevel`/`concealcursor`）。这两处封装在 collect/render 内，Vim/Neovim 特定 API 不泄漏给状态机与输入环。目标只携带 `(lnum, col)`、字节长度与显示宽度；Neovim 移植时替换 collect/render，状态机与输入环可以按同构逻辑重写。

版本要求 Vim 9.0.0132 以上，且需要 `+textprop` 与 `+conceal`：内联虚拟文字在 9.0.0067 引入，9.0.0132 修正了虚拟文字的多字节处理。启动时检查 `has('textprop')`、`has('conceal')`、`exists('*prop_add')`、`exists('*matchaddpos')`、`exists('*screenpos')`、`exists('*getcharstr')`；缺一就在启动阶段报错，不提供静默降级。

性能上只扫描窗口可见行（`w0..w$`），先用字符/拼音条件筛出候选，再对候选调用 `screenpos()`；渲染时最多约 198 个标签 prop、每窗口一次 `matchaddpos()`（最多 198 个位置），规模可控。不会对整个 buffer 做正则或全量字符遍历。

### 2.6 边界情形与统一原则

剩余边界行为按一个原则决定：**任何影响"标注与所见一致"的情形，宁可缩小目标集合，也不允许出现错位、无主标签或数字与屏幕不符。**由此推出：

- 折叠行内的目标不进入候选集（`foldclosed()`）；第一版不支持"展开折叠后跳转"。
- 光标正踩着的匹配字符不进入候选集。
- 不可见字符不进入候选集（严格按 `screenpos()` 判断，且扫描范围限定在 `w0..w$`）；`wrap` 续行、`nowrap` + 水平滚动都按实际窗口显示算。`w0..w$` 与 `screenpos` 是"且"的关系：默认 `display` 下，窗口底部的超长行可能只画 `@` 标记而内容未显示，这类行不在扫描范围内。
- 每方向超过 `g:square_dance_max_targets` 的目标不标注；按阅读序保留最近的，提示中说明截断；设置值夹在 1..99。中文文档的常用首字母下，较大窗口或密集文本可能触发这条；help 中说明“先取消、把光标移近再发起回合”是到达 99 名以外目标的唯一手段。
- 同一 buffer 在 split 中显示两次时，所有窗口都加 conceal、都显示数字；编号按当前窗口的光标算（D7）。help 中说明这一点。
- 回合是模态的：普通按键由 `getcharstr()` 读取，不会执行滚动命令；鼠标滚动不保证支持。会话期间窗口 resize 或滚动不会重新编号；标签是位置属性，会跟着文本走。
- 空行、行尾、`virtualedit` 情况下光标可能不在某个字符上；光标位置仍用 `(line('.'), col('.'))` 参与阅读序比较，目标按同一坐标系排序。
- 无匹配时提示后结束；目标键非法时提示并继续等待；编号非法时提示并回退；目标数超过上限时截断并提示；退出后不留下标签、不留下 conceal match、`conceallevel`/`concealcursor` 恢复原值。
- `rightleft` 第一版不支持：`start()` 检查 `&rightleft` 后拒绝执行并提示，避免屏幕阅读方向反转导致的错位。
- 会话开始记录 `b:changedtick`；跳转前若已变化（外部 autocmd/timer 改了 buffer），取消回合并提示，避免跳到已移动的位置。
- 目标字符在会话期间不可见（被数字覆盖），这是 EasyMotion 式的预期行为；会话结束后原字符恢复。
- 1 格宽目标 + 两位数字标签会把后续文本右移 1 格（见 2.4）；这是唯一不守恒的情形。中文文档里英文目标很少，且只在其名次 ≥10 时发生，属于附带场景；文档中说明，不做复检。

## 3. 核心数据结构

核心数据结构由 2.2–2.5 的视图推导出来：目标位集合承载编号，拼音字典提供命中判断，渲染句柄保证清理，Session 承载输入环状态。没有为"标签候选集"单独立结构——默认配置下标签总数最多约 198，输入环的数字累积与 `j`/`k` 终止是常量时间，建 Trie 在这里是伪需求。

```mermaid
classDiagram
    class Target {
        label: String         如 "7"、"10"
        dir: after|before     向后 | 向前
        lnum: Number
        col: Number           目标字符 byte 列
        len: Number           目标字符 byte 长度（conceal 用）
        width: Number         目标字符显示宽度（1 或 2）
        rank: Number          同方向内从 1 开始的序号
    }
    class TargetSet {
        key: String
        after: Target[]       向后，阅读序升序
        before: Target[]      向前，阅读序降序
        cursor_lnum: Number
        cursor_col: Number
    }
    class PinyinDict {
        首字母 -> 汉字串, 懒加载缓存
    }
    class WindowAnnotation {
        winid: Number
        match_id: Number      matchaddpos('Conceal') 的返回值
        conceallevel: Number 会话前的原值
        concealcursor: String 会话前的原值
    }
    class RenderHandles {
        bufnr: Number
        windows: WindowAnnotation[]
        label_prop_ids: Number[]
    }
    class Session {
        key: String
        input: String         当前 count 字符串
        targets: TargetSet
        handles: RenderHandles
        phase: reading|annotated
        changedtick: Number
    }
    TargetSet "1" *-- "N" Target
    PinyinDict ..> TargetSet : collect() 命中判断所用
    RenderHandles *-- WindowAnnotation
    Session *-- TargetSet
    Session *-- RenderHandles
```

五条值得显式写下的约束：

- `Target` 的位置只有 `(lnum, col)` 字节坐标；`len` 是字节长度（conceal 与高亮都按字节）；`width` 是显示宽度（1 或 2），决定标签补几个空格；`rank`、`label` 都是一次性派生的。编码时禁止在输入环中途重算编号——标注态一旦生成，几何不再变化。
- `TargetSet` 把两个方向分开保存，每个方向内部已按阅读序排好；没有全局距离，也不做跨方向合并。
- 渲染句柄把"绘制"与"清理"绑定在同一处创建：标签 prop 的负 id、每窗口的 match id、每窗口保存的 `conceallevel`/`concealcursor` 都在这里，这是 `try/finally` 零残留的前提；`bufnr` 用于限定 prop 操作的目标 buffer。
- 拼音字典是纯数据文件（Vimscript 字典格式），换五笔/双拼码表时不改代码。
- Session 是输入环的显式状态；如果实现时把它放进 `prompt_label()` 的局部变量，也必须在接口注释中说明，不能让它变成隐式全局状态。

## 4. 接口定义

用户的直接操作界面只有一个映射；其余是 autoload 层内部接口。它们在一次跳转回合中的关系是：**start() 驱动状态机；collect() 产出已编号的 TargetSet；render() 隐藏目标字符并覆盖数字、返回句柄；prompt_label() 读完 `[count](j|k)` 返回命中的目标位；jump() 移动光标；clear() 释放渲染句柄并恢复窗口选项。**

```vim
" 发起一次跳转回合，驱动状态机直到跳转或取消。无返回值。
" 内部负责 ready-check、读目标键、collect/render、prompt、jump、清理。
function! square_dance#start() abort

" 收集当前窗口屏幕可见区内与 key 匹配的目标位：识别英文与拼音首字母，
" 剔除光标自身位、折叠位与不可见位，按阅读序分成 after/before 两组，
" 各自按方向排序、截断到 max_targets、生成数字标签与显示宽度。
" 返回 TargetSet；无匹配时两组都为空。
function! square_dance#engine#collect(key) abort

" 为 TargetSet 隐藏目标字符并在原格覆盖数字：每个显示该 buffer 的窗口
" 加一份 conceal match 并临时设置 conceallevel/concealcursor，标签用
" text prop 绘制。不修改 a:targets，返回渲染句柄，供 clear() 释放。
function! square_dance#engine#render(targets) abort

" 标签输入环：按 2.3 节规则读 [count](j|k)，返回命中的 Target；
" 用户取消时返回 v:null。
function! square_dance#engine#prompt_label(targets) abort

" 把光标移动到目标字符所在 (lnum, col)；不修改 jumplist。
function! square_dance#engine#jump(target) abort

" 删除标签 prop 与每窗口的 conceal match，恢复 conceallevel/concealcursor；
" 可重复调用。
function! square_dance#engine#clear(handles) abort

" 返回首字母为 key 的全部常用字串；首次调用从 data/ 加载并缓存。
function! square_dance#pinyin#get(key) abort
```

面向用户的部分：

- `nnoremap <silent> <Plug>(SquareDanceEnter) :<C-u>call square_dance#start()<CR>`；`nmap <silent> <C-s> <Plug>(SquareDanceEnter)`。用 `<Plug>` 间接映射，用户可改绑。readme 选定的 `<C-s>` 作为默认值写入映射，但 help 中注明终端 XOFF（流控制）问题与替代建议。
- 高亮组 `SquareDanceLabelBackward`（向后数字，默认从 `LineNr` 派生）与 `SquareDanceLabelForward`（向前数字，默认从 `CursorLineNr` 派生），用户可覆盖。目标字符被 conceal 隐藏，不再有单独的目标高亮组。
- 设置项：`g:square_dance_max_targets`（默认 99，按方向计，只可调小，取值 1..99）、`g:square_dance_ignorecase`（默认 1）。第一版不设 `scope` 或 `numbering` 设置：可见区与"每方向一套数字"已由设计固定。
- help 中说明：数字覆盖在目标字符上（目标字符在会话期间隐藏）；方向用 `j`（向后）/`k`（向前），空 count 等于 1；不再需要回车；同一 buffer 的所有 split 都会显示数字；会话期间临时设置 `conceallevel`/`concealcursor`（其他 conceal 会被完全隐藏，结束后恢复）；某方向超过 9 个目标时两位数标签在 1 格宽字符上会多占 1 格；Vim 9.0.0132+ 且需要 `+textprop`/`+conceal`；`rightleft` 不支持。

接口完备性校验：状态机的每条转移都能对应到 start()/prompt_label() 内的一个循环分支；2.2–2.5 中的每个动作（识别、过滤、排序、编号、覆盖、读键、跳转、清理）都有接口承接；没有悬空的概念。

## 5. 验证与测试

这份设计有两个容易"看起来对、实际不对"的点：覆盖式渲染的宽度守恒（conceal 与数字必须正好占住目标字符的格子），以及 `[count](j|k)` 输入环的边界。验证必须覆盖它们，不能只测"能跳"。

| 类别 | 用例 | 期望 |
|------|------|------|
| 编号 | 前后各有若干目标 | 向后 `1..N`，向前 `1..N`；屏幕上的 `2` 前后各一个，`2j`/`2k` 分别取两个 `2`；方向只由 `j`/`k` 决定 |
| 中文密度 | 95% 简体汉字的 fixture，常用首字母 `s`/`z`/`j`，每方向 30–120 个命中 | 两位数字标签正常；超过 99 时保留最近的 99 个并提示截断；`s` 同时覆盖 `s`/`sh`、`z` 覆盖 `z`/`zh` |
| 阅读序 | 同行前后、下一行、上一行、wrap 续行、hscroll | 先同行后邻行；向前方向反向；与屏幕阅读顺序一致 |
| 可见区 | 折叠行、光标自身、屏幕外字符、wrap 尾部、hscroll 外侧、`@@@` 长行 | 不参与编号 |
| 覆盖渲染 | 中文、tab、`list`、宽字符、相邻目标、目标字符为数字 | 数字落在目标字符格内、行宽不变、无错位、无残留 |
| 覆盖渲染边界 | 1 格字符 + 1 位数字；2 格字符 + 1/2 位数字；行尾目标；wrap 边界 | 不换行、不位移；2 格字符用前导空格右对齐；1 格字符 + 2 位数字允许 +1 |
| conceal 现场 | 目标在光标行；`conceallevel` 原值 0/1/2；markdown 链接等既有 conceal | 光标行也隐藏；结束后 `conceallevel`/`concealcursor` 恢复；既有 conceal 恢复 |
| 输入环 | `j`/`k`、`1j`、`1k`、`10j`、`12k`、`2x`、`0`、`3j` 无目标、Esc 分层、Ctrl-C | 按 2.3 表格；非法键只丢最后一键；无目标保留 count |
| 上限 | 每方向超过 `g:square_dance_max_targets` | 保留最近的；提示截断；99 时两位数字可用 |
| 多窗口 | 同一 buffer 在两个 split 中 | 两个窗口都隐藏字符并显示数字；编号按当前窗口光标算 |
| 会话失效 | 会话期间外部改动 buffer | `b:changedtick` 变化时取消并提示 |
| 版本/特性 | 无 `+textprop`/`+conceal` 或旧 Vim | 启动阶段明确报错，不静默降级 |
| 性能 | 50 行中文密集命中、每方向 99 个标签 | 无明显卡顿；prop/match 数量与清理正确 |

自动化部分建议用 Vimscript 测试脚本覆盖编号、输入环、匹配、渲染宽度与清理；视觉部分用 `tmux capture-pane` 做回归截图，重点看中文对齐、wrap 边界、相邻标签、光标行 conceal 与两窗口一致性。本次设计阶段已经用这种方式验证了：40 列窗口行尾目标 + 1 位数字不换行；20 个汉字（40 格）最后一个字 + 两位数字正好覆盖；同一 buffer 只 conceal 当前窗口时另一个窗口会显示"字符 + 数字"，因此设计选择对所有窗口同步处理。

## 6. 变更历史

| 日期 | 变更原因和内容 |
| ---- | -------------- |
| 2026-11-04 | 初版：基于 readme.md 与现有插件调研建立设计（全局单一序列编号、前缀输入环、虚拟文字渲染 + 改写兜底、预生成拼音字典、可见区扫描） |
| 2026-11-05 | 按讨论结论修订：编号改为前后各一套；渲染改为内联 text prop；可见区改为严格 `screenpos()` 屏幕可见区；距离改为可见集合内的阅读序；`<CR>` 提交、无超时；每方向 99 可配置；明确 split 行为；确定 Vim 9.0.0132+、拼音数据构建与测试矩阵 |
| 2026-11-05 | 改为 relativenumber 式交互与覆盖式渲染：标签只显示数字，方向由 `[count](j\|k)` 给出（空 count 隐含 1，取消 `<CR>`）；用 `matchaddpos('Conceal')` 隐藏目标字符、等宽数字 text prop 覆盖原格；删除渲染后 `screenpos` 复检与两轮重编号；补充多窗口 conceal、`conceallevel`/`concealcursor` 保存恢复与方向高亮 |
| 2026-11-06 | 明确拼音数据来源：字表用 `kMandarin_8105.txt`（8105 字），读音用合并后的 `pinyin.txt` 以保留多音字；实施细节见 `implementation.md` |
| 2026-11-06 | 确认第一版只做简体中文（《通用规范汉字表》）；每方向 99 保持为固定上限，不提高 |

## 参考

- `readme.md`，本仓库的原始需求。
- pinyin-data：<https://github.com/mozillazg/pinyin-data>
- EasyMotion issue #402（改写 buffer 的 undo/linter 问题）：<https://github.com/easymotion/vim-easymotion/issues/402>
- EasyMotion PR #455（同构的小体量拼音字典方案）：<https://github.com/easymotion/vim-easymotion/pull/455>
- hop.nvim：<https://github.com/phaazon/hop.nvim>
- flash.nvim：<https://github.com/folke/flash.nvim>
- Vim 帮助：`:help textprop`、`:help virtual-text`、`:help conceal`、`:help conceallevel`、`:help matchaddpos()`、`:help screenpos()`、`:help getcharstr()`
