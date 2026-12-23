# square-dance 实施文档

## 0. 这份文档回答什么

[design.md](design.md)（2026-11-05 版）已经定下了交互与渲染：relativenumber 式的纯数字标签、`[count](j|k)` 输入、用 `matchaddpos('Conceal')` 把目标字符藏起来再盖一个等宽数字。本文回答剩下的问题：**这些决定如何落成可运行的 Vim 插件**——文件怎么分、每个函数怎么写、哪些 Vim API 的细节必须照顾、怎么测、按什么顺序交付。

本文不重复设计理由；涉及取舍的地方只给结论和 design.md 的章节号。设计变更时先改 design.md，再同步本文。

首要场景是**简体中文文档**（约 95% 以上是汉字，英文只是零散出现）。第一版只做简体；繁体不在 v1，后续换字表。因此实现与测试的优先级是：汉字目标密度、2 格宽度、两位数字标签、常用首字母下的 99 截断；英文目标是附带能力，“1 格字符 + 两位数字”的位移例外不是优化目标。

## 1. 交付物与目录

插件是纯 Vimscript，无运行期外部依赖；拼音字典在构建期生成。第一版只支持 Vim 9.0.0132+ 与简体中文，不包含 Neovim 与繁体字表。

```
plugin/square_dance.vim              ready-check、默认映射、高亮默认值
autoload/square_dance.vim            start()、会话状态、目标键读取、消息
autoload/square_dance/engine.vim     collect/render/prompt_label/jump/clear
autoload/square_dance/util.vim      纯函数：配置、命中、编号、标签文本、count 解析
autoload/square_dance/pinyin.vim     字典懒加载与查询
data/pinyin.vim                      构建产物：首字母 -> 汉字串
scripts/gen_pinyin.py                字典构建脚本（仓库交付物）
doc/square_dance.txt                 :help 文档
test/run.sh                          测试入口（单元 + 集成 + tmux 视觉）
test/unit.vim                        纯函数测试
test/integration.vim                 需要真实窗口的 collect/render/会话测试
test/visual/                         tmux 固定 fixture 与期望屏幕
```

`autoload/SquareDance` 的命名映射：`square_dance#engine#collect()` → `autoload/square_dance/engine.vim`，`square_dance#pinyin#get()` → `autoload/square_dance/pinyin.vim`。

## 2. 模块依赖与会话时序

依赖是单向的：`plugin` 只定义入口，`start()` 持有会话，`engine` 负责全部编辑器交互，`pinyin` 只读数据。状态机与输入环不直接碰 Vim 的窗口/文本 API，这是 Neovim 移植时保留的边界（design.md 2.5）。

```mermaid
flowchart LR
    P[plugin/square_dance.vim] --> S[autoload/square_dance.vim]
    S --> E[engine.vim]
    S --> Y[pinyin.vim]
    E --> U[util.vim]
    E --> Y
    Y --> D[data/pinyin.vim]
    E --> V[prop_add / matchaddpos / screenpos]
```

一次完整回合的调用顺序：

```mermaid
sequenceDiagram
    participant U as 用户
    participant S as start()
    participant E as engine
    participant Y as pinyin
    U->>S: <C-s>
    S->>U: 读目标键
    U->>S: t
    S->>E: collect('t')
    E->>Y: get(tolower('t'))
    Y-->>E: 汉字串
    E-->>S: TargetSet
    S->>E: render(targets)
    E-->>S: handles
    S->>U: square-dance [t]: 读 count 与 j/k
    U->>S: 1j
    S->>S: b:changedtick 检查
    S->>E: jump(target)
    S->>E: clear(handles)（finally）
```

## 3. 实现约定

### 3.1 代码风格

- 每个文件顶部 `scriptencoding utf-8`，并保存/恢复 `'cpo'`：`let s:save_cpo = &cpo` → `set cpo&vim` → 文件末尾还原。
- 函数一律 `function! ... abort`；脚本内辅助函数用 `s:` 前缀，不新增全局函数。
- 不使用 `:normal` 做光标移动（会带出 mark/jumplist 副作用）；`jump()` 只用 `cursor()`。
- 所有会留下屏幕状态的操作都配对 `try/finally`；清理函数必须可重复调用。

### 3.2 ready check

在 `plugin/square_dance.vim` 里检查一次，`square_dance#start()` 再检查一次（直接调用 autoload 的路径也要安全）：

| 检查 | 原因 |
|------|------|
| `v:version > 900 \|\| (v:version == 900 && has('patch-9.0.0132'))` | 内联虚拟文字的多字节修正 |
| `has('textprop')`、`has('conceal')` | 渲染与 conceal |
| `exists('*prop_add')`、`exists('*matchaddpos')`、`exists('*matchdelete')` | 标签与隐藏 |
| `exists('*screenpos')`、`exists('*getcharstr')` | 可见性、输入 |
| `exists('*win_findbuf')`、`exists('*win_id2tabwin')`、`exists('*setwinvar')`、`exists('*getwinvar')` | 多窗口与选项保存 |

不满足时：设置 `g:loaded_square_dance = 1`，不定义映射，`start()` 用 `echomsg` 说明缺什么并以 `ErrorMsg` 提示；不静默降级。plugin 文件与 autoload 文件各自做一次检查（两者不共享 `s:` 变量）：

```vim
let s:ready = -1
function! s:features_ok() abort
  if s:ready >= 0
    return s:ready
  endif
  let s:ready = (v:version > 900
        \ || (v:version == 900 && has('patch-9.0.0132')))
        \ && has('textprop') && has('conceal')
        \ && exists('*prop_add') && exists('*prop_type_add')
        \ && exists('*prop_type_get') && exists('*prop_remove')
        \ && exists('*matchaddpos') && exists('*matchdelete')
        \ && exists('*screenpos') && exists('*getcharstr')
        \ && exists('*win_findbuf') && exists('*win_id2tabwin')
        \ && exists('*setwinvar') && exists('*getwinvar') ? 1 : 0
  return s:ready
endfunction
```

### 3.3 配置与纯函数（util.vim）

可测试的纯逻辑集中放在 `autoload/square_dance/util.vim`，用公开函数暴露（后面 `test/unit.vim` 直接调用；不要用 `s:` 前缀，脚本局部函数跨文件不可见）：

```vim
" autoload/square_dance/util.vim
function! square_dance#util#max_targets() abort
  let n = get(g:, 'square_dance_max_targets', 99)
  if type(n) != v:t_number || n < 1
    let n = 99
  endif
  return n > 99 ? 99 : n
endfunction

function! square_dance#util#ignorecase() abort
  return get(g:, 'square_dance_ignorecase', 1) ? 1 : 0
endfunction

function! square_dance#util#hit(c, key, ic, cn) abort
  if a:c ==# a:key
    return 1
  endif
  if a:ic && tolower(a:c) ==# tolower(a:key)
    return 1
  endif
  return stridx(a:cn, a:c) >= 0
endfunction

function! square_dance#util#assign(list, max) abort
  if len(a:list) > a:max
    call remove(a:list, a:max, -1)
  endif
  let i = 1
  for t in a:list
    let t.rank = i
    let t.label = string(i)
    let i += 1
  endfor
endfunction

" 数字在目标字符的显示格里右对齐；宽度不足时返回完整数字（会多占格）
function! square_dance#util#label_text(rank, width) abort
  let label = string(a:rank)
  let pad = a:width - strdisplaywidth(label)
  return (pad > 0 ? repeat(' ', pad) : '') . label
endfunction

" 非法（前导 0 / 超过 99）返回 v:null；否则返回新的 count 串
function! square_dance#util#push_digit(input, digit) abort
  if a:input ==# '' && a:digit ==# '0'
    return v:null
  endif
  let cand = a:input . a:digit
  return str2nr(cand) > 99 ? v:null : cand
endfunction

" 名次不存在时返回 v:null
function! square_dance#util#resolve(list, num) abort
  if a:num < 1 || a:num > len(a:list)
    return v:null
  endif
  return a:list[a:num - 1]
endfunction
```

非数字或越界时回落到默认值，不报错——配置错误不应该阻断跳转。`engine` 和测试都走这些公开函数，不在各自文件内再复制一份。

### 3.4 文本属性类型与高亮

两个方向颜色不同，所以需要**两个** prop 类型（design.md 2.4）：

| prop 类型 | 方向（内部值） | 默认高亮组 |
|-----------|----------------|------------|
| `square_dance_label_backward` | `after`（按 `j` 取） | `SquareDanceLabelBackward`，默认 link `LineNr` |
| `square_dance_label_forward` | `before`（按 `k` 取） | `SquareDanceLabelForward`，默认 link `CursorLineNr` |

类型在 `render()` 里懒创建：

```vim
function! s:ensure_types() abort
  for [name, hl] in [
        \ ['square_dance_label_backward', 'SquareDanceLabelBackward'],
        \ ['square_dance_label_forward',  'SquareDanceLabelForward']]
    if empty(prop_type_get(name))
      call prop_type_add(name, {'highlight': hl})
    endif
  endfor
endfunction
```

`highlight default link ...` 放在 `plugin/square_dance.vim`，用户先设自己的高亮也能覆盖。

### 3.5 消息

- 提示/回显用 `echo`（瞬时，不堆消息）：`square-dance [t]: 3_`。
- 错误用 `echohl ErrorMsg | echomsg 'square-dance: ' . msg | echohl None`；不抛异常给用户界面。
- 渲染内部失败抛异常，由 `render()` 自己清理后交给 `start()` 报错。
- `square_dance#error(msg)` 是公开的错误输出；`s:msg(msg)` 是同一文件内的瞬时提示。`pinyin.vim` 与 `engine.vim` 是独立脚本，不能访问 `autoload/square_dance.vim` 的 `s:` 函数，跨文件一律走这个公开函数或各自内联：

```vim
" autoload/square_dance.vim
function! square_dance#error(msg) abort
  echohl ErrorMsg | echomsg 'square-dance: ' . a:msg | echohl None
endfunction
function! s:msg(msg) abort
  echo 'square-dance: ' . a:msg
endfunction
```

`engine.vim` 的 `prompt_label()` 也要输出提示，所以在该文件内再定义一份同样的 `s:msg()`（或直接内联 `echo`）；不要跨文件调用 `s:`。

## 4. 实现层数据结构

```vim
let s:session = {}   " 空表示空闲；非空表示回合进行中
```

| 结构 | 字段 | 约束 |
|------|------|------|
| Target | `label`、`dir`（`after`/`before`）、`lnum`、`col`、`len`、`width`、`rank` | `col`/`len` 是字节；`width` 是 `strdisplaywidth()`；`after` 按阅读序升序，`before` 降序 |
| TargetSet | `key`、`after`、`before`、`cursor_lnum`、`cursor_col` | 两个数组互不共享编号 |
| Handles | `bufnr`、`windows`、`label_prop_ids` | `label_prop_ids` 是 `prop_add()` 返回的负 id；`windows` 每项见下 |
| WindowAnnotation | `winid`、`match_id`、`conceallevel`、`concealcursor` | 保存的是会话前的原值；`match_id` 是 `matchaddpos()` 的返回值 |
| Session | `key`、`targets`、`handles`、`changedtick` | `changedtick` 在 `collect()` 之后、`render()` 之前记录；design.md §3 的 `input`/`phase` 由 `prompt_label()` 的局部变量与 `start()` 的执行位置承担（design.md §3 允许这样做，接口注释要写明） |

## 5. start() 主流程

`start()` 持有会话并保证清理；它不实现具体算法。

```vim
function! square_dance#start() abort
  if !empty(s:session)
    return
  endif
  if !s:features_ok()
    call square_dance#error('missing feature; see :help square-dance-requirements')
    return
  endif
  if &l:rightleft
    call square_dance#error('rightleft is not supported')
    return
  endif

  let key = s:read_key()
  if key ==# ''
    return
  endif

  let targets = square_dance#engine#collect(key)
  if empty(targets.after) && empty(targets.before)
    call s:msg('no visible target for "' . key . '"')
    return
  endif

  let s:session = {'key': key, 'targets': targets,
        \ 'handles': {}, 'changedtick': b:changedtick}
  try
    let s:session.handles = square_dance#engine#render(targets)
    let target = square_dance#engine#prompt_label(targets)
    if target is v:null
      return
    endif
    if b:changedtick != s:session.changedtick
      call s:msg('buffer changed; session cancelled')
      return
    endif
    call square_dance#engine#jump(target)
  catch /^square-dance:/
    call square_dance#error(
          \ substitute(v:exception, '^square-dance:\s*', '', ''))
  finally
    if !empty(s:session.handles)
      call square_dance#engine#clear(s:session.handles)
    endif
    let s:session = {}
    redraw
  endtry
endfunction
```

### 5.1 读目标键

```vim
function! s:read_key() abort
  while 1
    echo 'square-dance: '
    try
      let k = getcharstr()
    catch /^Vim:Interrupt$/
      return ''
    endtry
    if k ==# "\<Esc>" || k ==# "\<C-C>"
      return ''
    endif
    if strchars(k) == 1 && char2nr(k) >= 0x21 && char2nr(k) <= 0x7e
      return k
    endif
    call s:msg('target key must be a printable ASCII character')
  endwhile
endfunction
```

要点：

- `getcharstr()` 返回的是字符串；Esc/Ctrl-C 用字符比较，特殊键（方向键等）`strchars()` 大于 1，会落到非法分支。
- 空格（0x20）不接受；这是 design.md D8 的范围。
- Ctrl-C 在某些上下文抛 `Vim:Interrupt`，`try/catch` 统一按取消处理。

## 6. collect()

`collect()` 只做筛选、排序、编号；所有 Vim 屏幕 API 在这里调用一次，且发生在任何 conceal/标签之前，所以 `screenpos()` 返回的是真实位置（design.md 2.2）。

```vim
function! square_dance#engine#collect(key) abort
  let winid = win_getid()
  let [clnum, ccol] = [line('.'), col('.')]
  let ic = square_dance#util#ignorecase()
  let is_letter = a:key =~# '^[A-Za-z]$'
  let cn = is_letter
        \ ? square_dance#pinyin#get(ic ? tolower(a:key) : a:key)
        \ : ''
  let after = []
  let before = []

  for lnum in range(line('w0'), line('w$'))
    if foldclosed(lnum) != -1
      continue
    endif
    let col = 1
    for c in split(getline(lnum), '\zs')
      if square_dance#util#hit(c, a:key, ic, cn)
            \ && !(lnum == clnum && col == ccol)
        let sp = screenpos(winid, lnum, col)
        if sp.row != 0 && sp.col != 0
          let t = {'dir': (lnum > clnum || (lnum == clnum && col > ccol))
                \        ? 'after' : 'before',
                \ 'lnum': lnum, 'col': col, 'len': len(c),
                \ 'width': strdisplaywidth(c)}
          call add(t.dir ==# 'after' ? after : before, t)
        endif
      endif
      let col += len(c)
    endfor
  endfor

  call reverse(before)          " 阅读序升序 -> 离光标最近的排第一
  let max = square_dance#util#max_targets()
  call square_dance#util#assign(after, max)
  call square_dance#util#assign(before, max)
  return {'key': a:key, 'after': after, 'before': before,
        \ 'cursor_lnum': clnum, 'cursor_col': ccol}
endfunction
```

`cn` 在 collect 入口算一次：`ignorecase` 打开时用 `tolower(key)` 查字典，关闭时直接用 `key`；字典键是小写，所以大写键关闭 ignorecase 时得到空串，中文不会命中（design.md D8）。`hit`/`assign` 的实现见 §3.3。

要点与坑：

- 扫描范围 `line('w0')..line('w$')`；`w$` 不含只画 `@` 标记的行，这与 `screenpos()` 的“且”关系一致（design.md 2.6）。
- `split(getline(lnum), '\zs')` 按字符切；字节列由 `len(c)` 累加，不能用字符下标当字节列。
- `screenpos()` 只对命中的字符调用，不逐字符调用。
- 光标自身用 `(lnum, col)` 精确比较剔除；`virtualedit` 下光标可能在行尾之外，仍按字节坐标比较。
- `before` 先按阅读序升序收集，`reverse()` 后变成“最近优先”；`after` 天然升序。
- 编号就是截断后的名次，`rank`/`label` 一次生成，回合中不再重算。

## 7. render() 与 clear()

`render()` 负责把数字盖到目标字符上，并把“每个显示该 buffer 的窗口”的 conceal 与选项一起保存到句柄里。

```vim
function! square_dance#engine#render(targets) abort
  call s:ensure_types()
  let handles = {'bufnr': bufnr('%'), 'windows': [], 'label_prop_ids': []}
  try
    let positions = []
    for t in a:targets.after + a:targets.before
      call add(positions, [t.lnum, t.col, t.len])
    endfor
    if empty(positions)
      return handles
    endif

    " 先隐藏字符，再盖数字：第一帧就是正确的
    for winid in win_findbuf(handles.bufnr)
      " 先入句柄再改选项：任何一步失败，clear() 都能恢复这个窗口
      let wa = {'winid': winid, 'match_id': -1,
            \ 'conceallevel': getwinvar(winid, '&conceallevel'),
            \ 'concealcursor': getwinvar(winid, '&concealcursor')}
      call add(handles.windows, wa)
      call setwinvar(winid, '&conceallevel', 2)
      if stridx(wa.concealcursor, 'n') < 0
        call setwinvar(winid, '&concealcursor', 'n' . wa.concealcursor)
      endif
      let wa.match_id = matchaddpos('Conceal', positions, 10, -1,
            \ {'window': winid})
      if wa.match_id < 0
        throw 'conceal: matchaddpos() failed'
      endif
    endfor

    for t in a:targets.after + a:targets.before
      let text = square_dance#util#label_text(t.rank, t.width)
      let type = t.dir ==# 'after'
            \ ? 'square_dance_label_backward'
            \ : 'square_dance_label_forward'
      call add(handles.label_prop_ids,
            \ prop_add(t.lnum, t.col,
            \          {'type': type, 'text': text, 'bufnr': handles.bufnr}))
    endfor

    redraw
    return handles
  catch
    call square_dance#engine#clear(handles)
    throw 'square-dance: ' . v:exception
  endtry
endfunction
```

`clear()`：

```vim
function! square_dance#engine#clear(handles) abort
  if empty(a:handles)
    return
  endif
  if bufexists(a:handles.bufnr)
    for id in a:handles.label_prop_ids
      call prop_remove({'id': id, 'bufnr': a:handles.bufnr})
    endfor
  endif
  let a:handles.label_prop_ids = []

  for wa in a:handles.windows
    if win_id2tabwin(wa.winid)[0] == 0
      continue
    endif
    if wa.match_id > 0
      call matchdelete(wa.match_id, wa.winid)
    endif
    call setwinvar(wa.winid, '&conceallevel', wa.conceallevel)
    call setwinvar(wa.winid, '&concealcursor', wa.concealcursor)
  endfor
  let a:handles.windows = []
endfunction
```

已验证的 API 细节（Vim 9.2）：

- `matchaddpos('Conceal', positions, 10, -1, {'window': winid})` 可以给**非当前窗口**加 match；`matchdelete(id, winid)`、`getmatches(winid)` 也接受窗口 ID。跨 tab 的窗口同样按 winid 传；如果目标 Vim 版本不支持 `window` 键（本机 9.2 支持），回退 `win_execute(winid, 'call matchaddpos(...)')`，集成测试里覆盖。
- `setwinvar(winid, '&conceallevel', 2)` / `getwinvar(winid, '&conceallevel')` 操作的是窗口局部选项，不会影响别的窗口。
- **不要**给 `matchaddpos` 传 `{'conceal': ' '}` 之类的 cchar：那会给被隐藏的字符留一个占位格，宽度就不守恒了。`conceallevel=2` + 无 cchar 才是零宽。
- `concealcursor` 默认空，光标所在行的目标不会被隐藏；会话期间必须包含 `n`，结束后恢复原串。
- 带 `text` 的 `prop_add()` 自动分配**负** id，按返回值 `prop_remove({'id': id, 'bufnr': bufnr})` 可以删除；带文本的 prop 不能同时给 `length`/`end_lnum`。
- `prop_add()`、`matchaddpos()`、`setwinvar()` 都不会改变 `b:changedtick`，所以 `changedtick` 检查只对真正的文本修改生效。
- 标签文本右对齐由 `square_dance#util#label_text()` 负责（§3.3）：汉字 2 格 + 一位数得到 `" 1"`，两位数是 `"10"`。ASCII 目标 + 两位数字时 `pad < 0`，文本是 `"10"`，这一行会右移 1 格（design.md 2.4 已接受）。

## 8. 标签输入环

`prompt_label()` 是纯输入循环，不碰窗口；它只读 `TargetSet` 并返回一个 `Target` 或 `v:null`。

```vim
function! square_dance#engine#prompt_label(targets) abort
  let input = ''
  while 1
    echo 'square-dance [' . a:targets.key . ']: ' . input . '_'
    try
      let k = getcharstr()
    catch /^Vim:Interrupt$/
      return v:null
    endtry

    let n = char2nr(k)
    if n == 27                       " Esc
      if input ==# ''
        return v:null
      endif
      let input = ''
      continue
    elseif n == 3                    " Ctrl-C
      return v:null
    endif

    if k =~# '^\d$'
      let cand = square_dance#util#push_digit(input, k)
      if cand is v:null
        call s:msg('invalid count')
        continue
      endif
      let input = cand
      continue
    endif

    if k ==# 'j' || k ==# 'k'
      let num = input ==# '' ? 1 : str2nr(input)
      let list = k ==# 'j' ? a:targets.after : a:targets.before
      let hit = square_dance#util#resolve(list, num)
      if hit is v:null
        call s:msg('there is no target ' . num)
        continue
      endif
      return hit
    endif

    call s:msg('invalid key')
  endwhile
endfunction
```

要点：

- 非法键（包括 `<CR>`）只提示，不改 `input`；这等价于“丢弃最后一键”（design.md 2.3 规则 4）。
- `j`/`k` 没有对应名次时保留 `input`，用户可以改按另一个方向或按 Esc（规则 3）。
- `<Esc>` 在非空时清空、空时退出；`Ctrl-C` 任何时刻取消。
- 数字只累积、不立即跳转；`<CR>` 不参与任何分支，所以不需要处理。
- `input` 的推进与解析在 `square_dance#util#push_digit()` / `square_dance#util#resolve()` 里（§3.3），`prompt_label()` 只做循环和消息；`test/unit.vim` 不需要模拟键盘。

## 9. jump()

```vim
function! square_dance#engine#jump(target) abort
  call cursor(a:target.lnum, a:target.col)
endfunction
```

目标在 collect 时已确认可见，所以不需要 `zz`/`zv`；`cursor()` 不改 jumplist，符合 design.md 的接口约定。清理在 `start()` 的 `finally` 里，光标移动时标签还在，下一帧随 `clear()` 一起消失。

## 10. 拼音数据与构建脚本

### 10.1 数据文件契约

`data/pinyin.vim` 是**可 `:source` 的 Vimscript 文件**（不是 `eval` 的表达式），因为文件头要保留上游许可证注释：

```vim
" generated by scripts/gen_pinyin.py from pinyin-data @ <commit>; do not edit
" source: https://github.com/mozillazg/pinyin-data
" license: <upstream license>
scriptencoding utf-8
let g:square_dance_pinyin_data = {
      \ 'a': '阿啊...',
      \ 'b': '八巴...',
      \ ...
      \ }
```

`pinyin#get()` 懒加载一次：

```vim
let s:dict = {}
let s:loaded = 0

function! square_dance#pinyin#get(key) abort
  if !s:loaded
    let s:loaded = 1
    let file = expand('<sfile>:p:h:h:h') . '/data/pinyin.vim'
    if filereadable(file)
      try
        execute 'source' fnameescape(file)
        let s:dict = get(g:, 'square_dance_pinyin_data', {})
        unlet! g:square_dance_pinyin_data
      catch
        let s:dict = {}
        call square_dance#error('failed to load pinyin data: ' . v:exception)
      endtry
    else
      call square_dance#error('pinyin data not found: ' . file)
    endif
  endif
  return get(s:dict, a:key, '')
endfunction
```

路径：`autoload/square_dance/pinyin.vim` → `<sfile>:p:h:h:h` 是仓库根。

### 10.2 生成脚本

`scripts/gen_pinyin.py` 的输入、输出与可复现性：

- 固定上游 commit；脚本里记录该 commit，并把 `pinyin.txt` 与字表的 sha256 写进头部注释。
- 读音来源用合并后的 `pinyin.txt`（`U+XXXX: pinyin1,pinyin2 # 字`），按逗号拆分，这样多音字会出现在每个相关首字母下；只用 `kMandarin_8105.txt` 会退化成单读音。
- 第一版固定简体：字表取 `kMandarin_8105.txt` 的 8105 个码位（《通用规范汉字表》），与 design.md D10/2.5 一致。`--charset` 为后续更换字表（繁体/更小字表）预留；换字表时必须给出字表来源，不要用频率猜测，也不要在不同来源之间混用码位。
- 首字母取拼音的**第一个字母**：对带声调的拼音做 `unicodedata.normalize('NFD', p)[0]` 再过滤 `a-z`（`zhōng` → `z`，`lǜ` → `l`）。因为输入键只有一个字符，`zh`/`ch`/`sh` 只能按 `z`/`c`/`s` 命中；help 与 README 里要把这条写清楚，避免用户以为 `zh` 是一个键。
- 输出 26 个键（缺的给空串），每个键内的字符按码位排序，保证生成结果稳定；字符串用 `json.dumps(..., ensure_ascii=False)` 生成双引号 Vimscript 字符串。
- 提供 `--check` 模式：重新生成并与 `data/pinyin.vim` 比较，供 CI 使用。
- 生僻字扩充：生成文件会被重新生成覆盖，用户扩充建议走单独的文件/变量（见 §14 的待决项），不要把手工修改写进生成文件。

## 11. 用户界面

- 映射（`plugin/square_dance.vim`）：
  ```vim
  nnoremap <silent> <Plug>(SquareDanceEnter) :<C-u>call square_dance#start()<CR>
  nmap <silent> <C-s> <Plug>(SquareDanceEnter)
  ```
  只做 normal 模式；`<Plug>` 让用户可改绑。
- 高亮默认值：
  ```vim
  highlight default link SquareDanceLabelBackward LineNr
  highlight default link SquareDanceLabelForward  CursorLineNr
  ```
- 设置项：`g:square_dance_max_targets`（默认 99，夹在 1..99）、`g:square_dance_ignorecase`（默认 1）。
- `doc/square_dance.txt` 至少包含：
  - `square-dance`、`square-dance-usage`、`square-dance-options`、`square-dance-highlight`、`square-dance-limitations` 标签；
  - 数字覆盖目标字符、字符在会话期间隐藏；
  - `[count](j|k)`、空 count = 1、不需要回车、Esc 分层、Ctrl-C；
  - 所有 split 同步 conceal；会话期间 `conceallevel`/`concealcursor` 被临时修改（其他 conceal 会被完全隐藏）；
  - 某方向超过 9 个目标时两位数字在 1 格字符上会多占 1 格；
  - 输入键只有一个字符，`zh`/`ch`/`sh` 按首字母 `z`/`c`/`s` 命中；
- 版本要求与 `rightleft` 不支持。
- 写完后 `:helptags doc/` 检查标签。

## 12. 测试计划

### 12.1 单元测试（不需要窗口）

`test/unit.vim` 用 `assert_*` 覆盖纯函数：

- `square_dance#util#hit()`：大小写、ignorecase 开关、中文首字母、标点、`j`/`k` 作为目标字符。
- `square_dance#util#assign()`：截断、rank/label、after/before 的方向顺序。
- `square_dance#util#push_digit()`：`1` → `12`、前导 0、>99、空输入。
- `square_dance#util#resolve()`：`j`/`k`、空 count = 1、越界返回 `v:null`。
- `square_dance#util#label_text()`：`(1, 2)` → `" 1"`、`(10, 2)` → `"10"`、`(1, 1)` → `"1"`、`(10, 1)` → `"10"`（后者允许溢出）。

### 12.2 集成测试（真实窗口，tmux 或 `script`）

`test/integration.vim` 固定窗口大小、构造 fixture buffer，直接调用 `collect()`/`render()`/`clear()`：

- `collect()`：行内前后、跨行、wrap 续行、hscroll、折叠、光标自身、屏幕外字符；断言 `after`/`before` 的 `(lnum, col, label, width)`。
- 中文密度：95% 简体汉字的 fixture，常用首字母 `s`/`z`/`j`，每方向 30–120 个命中；断言两位数字标签、超过 99 时保留最近的 99 个、`s` 同时覆盖 `s`/`sh`、`z` 覆盖 `z`/`zh`。
- `render()`：`prop_list()` 里标签文本与类型正确、每个窗口 `getmatches(winid)` 有 1 个 conceal match、`&conceallevel == 2`、`&concealcursor` 含 `n`；CJK 标签宽度正确。
- `clear()`：`prop_list()` 空、`getmatches()` 恢复原数量、`&conceallevel`/`&concealcursor` 恢复；连续调用两次不报错。
- `start()` 端到端：用 `feedkeys("t1j", 't')` 预置键入，调用 `start()`，断言光标位置、无残留；再测取消路径（Esc/Ctrl-C）与 `b:changedtick` 变化路径。
- 多窗口：`split` 后两个窗口都断言 conceal 与标签；关闭其中一个再 `clear()`。
- 1 格字符 + 两位数字：断言“+1 格”行为与文档一致（不要把它当 bug 修掉）。
- 性能：50 行、密集命中、每方向 99 个目标，`reltime()` 记录 `collect()+render()`；目标是在开发机上从按键到提示 < 100ms，超出时先看 `screenpos()` 调用次数。

### 12.3 视觉回归

`test/visual/` 用 tmux 固定 80×24/40×24，按 `tmux capture-pane -p` 与期望文本比较：

- 中文密集屏（95% 汉字，常用首字母 `s`/`z`）：两位数字占满 2 格、超过 99 的截断提示正确；
- 40 列窗口，行尾目标 + 1 位数字：不换行；
- 20 个汉字（40 格），最后一个字 + 两位数字：数字正好覆盖；
- 目标在光标行：字符被隐藏（验证 `concealcursor`）；
- split：两个窗口一致；只对当前窗口加 match 的反例保留为对照；
- markdown/LaTeX 既有 conceal：会话期间被完全隐藏，结束后恢复；
- 1 格字符 + 两位数字：+1 格的已知行为。

视觉测试固定 `-Nu NONE -i NONE`，避免用户的配色/选项干扰；期望文本只比较字符位置，不比较颜色（颜色用 `screenattr()` 单独抽查）。

## 13. 实施顺序与验收

| 阶段 | 内容 | 验收 |
|------|------|------|
| M0 | `plugin/`、autoload 骨架、ready check、映射、高亮默认值、`doc/` 空壳 | 缺特性时给出明确错误；`:helptags` 通过 |
| M1 | 字典生成脚本、`pinyin#get()`、`collect()`、单元测试 | fixture 上的 TargetSet 与期望完全一致；字典可重建 |
| M2 | `render()`/`clear()`、集成测试、tmux 视觉脚本 | 覆盖、宽度守恒（CJK）、清理零残留、split 一致 |
| M3 | `prompt_label()`、`jump()`、`start()` 会话与异常路径 | 完整回合、Esc 分层、取消、changedtick、无残留 |
| M4 | help、readme 同步、性能与边界、发布 | design.md §5 测试矩阵全部通过 |

M1 和 M2 可以并行（都依赖数据结构约定）；M3 依赖 M2 的句柄格式；M4 在 M3 之后一次性收口。

## 14. 风险与待决

| 项 | 处理 |
|----|------|
| 1 格字符 + 两位数字标签 +1 格 | 设计已接受；测试断言其行为，不做“修复” |
| `conceallevel=2` 让窗口内其他 conceal 完全隐藏 | 保存/恢复；help 明示；会话很短 |
| `concealcursor` 影响光标行的其他 conceal | 只加 `n`、保存原串恢复；help 明示 |
| 会话期间用户改 `conceallevel`/`concealcursor` | 清理时恢复原值会覆盖用户改动；接受的边界，help 说明 |
| 窗口在会话中被关闭 | `win_id2tabwin()` 检查后跳过；match 随窗口销毁 |
| 窗口 resize / 滚动 | 标签是位置属性，不重新编号；help 说明不是动态重排 |
| `matchaddpos()` 返回 -1 | 抛异常 → `render()` 清理 → `start()` 报错，不做只标一半的降级 |
| 同一 buffer 多窗口 | 全部加 match 和标签；编号按当前窗口光标（design.md D7） |
| 中文常用首字母密度 | 99 是产品确认的固定上限（只可调小）；超限保留最近的 99 个并提示，超限时“取消 + 移动光标再发起”是唯一手段，help 说明；测试覆盖 `s`/`z`/`j` 的密集 fixture |
| 字表范围 | 第一版固定简体 8105（`kMandarin_8105.txt`）；更小/繁体字表不在 v1，`--charset` 为后续预留 |
| 英文 1 格 + 两位数字 | 中文文档中少见；按已知 +1 格处理，不作为 bug 修 |
| 生僻字扩充 vs 生成文件覆盖 | v1 先不做；建议后续用独立的 `data/pinyin_extra.vim` 或 `g:square_dance_pinyin_extra` 合并 |
| `rightleft` | `start()` 直接拒绝；help 说明 |
| 目标字符在会话期间不可见 | EasyMotion 式预期行为；help 说明 |
| Neovim | 不在第一版；collect/render 的 API 边界已隔离，后续替换这两处 |

## 15. 代码评审检查清单

- [ ] ready check 覆盖版本、`+textprop`、`+conceal`、`matchaddpos`、`screenpos`、`getcharstr`、窗口 API。
- [ ] 所有会画东西的路径都有 `try/finally`；`clear()` 幂等。
- [ ] `collect()` 用 `w0..w$` + `foldclosed()` + `screenpos()`，光标自身剔除，字节列正确。
- [ ] after/before 的方向、排序、rank、label、width 与 design.md 2.2 一致。
- [ ] 标签右对齐补空格；CJK 2 格、ASCII 1 格、1 格 + 两位数字的例外都覆盖。
- [ ] conceal 不传 cchar；`conceallevel=2`；`concealcursor` 含 `n`；所有 `win_findbuf()` 窗口都处理。
- [ ] 每个窗口的 match id 与原选项都进句柄；恢复顺序正确。
- [ ] `prompt_label()` 的 `[count](j|k)`、空 count = 1、Esc 分层、无目标保留 count、`<CR>` 非法。
- [ ] `jump()` 用 `cursor()`，不改 jumplist。
- [ ] `b:changedtick` 在 collect 后记录、jump 前检查。
- [ ] 配置夹在 1..99；`ignorecase` 关闭时大写键不命中中文。
- [ ] `util.vim` 的纯函数有单测；`engine.vim` 不再复制一份逻辑。
- [ ] 拼音数据可复现（commit、sha256、`--check`），加载失败有提示。
- [ ] 中文密集 fixture（95% 简体汉字、`s`/`z`/`j`）覆盖两类标签宽度与 99 截断。
- [ ] 第一版简体字表已确认；繁体不在 v1；`--charset` 可复现。
- [ ] 单元/集成/视觉测试通过；`design.md` §5 矩阵逐项有对应用例。

## 16. 变更历史

| 日期 | 变更原因和内容 |
| ---- | -------------- |
| 2026-11-06 | 初版：把 design.md 的 relativenumber 输入与 conceal 覆盖式渲染落成文件划分、函数实现、测试与里程碑 |
