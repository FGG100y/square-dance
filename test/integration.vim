set encoding=utf-8
set runtimepath^=.
set noshowcmd noruler
runtime plugin/square_dance.vim

function! s:jump(keys, expected) abort
  let before = [getmatches(), @/, b:changedtick, changenr(), histnr('/')]
  call feedkeys(a:keys, 'nt')
  call square_dance#start()
  call assert_equal(a:expected, [line('.'), col('.')], a:keys . execute('messages'))
  call assert_equal(before, [getmatches(), @/, b:changedtick, changenr(), histnr('/')])
endfunction

try
  call setline(1, ['提高系统的稳定性。','网络不稳定时重试。','请检查配置。'])
  call cursor(3, 1)
  call matchaddpos('ErrorMsg', [[3,1,3]])
  call s:jump("wdx\<BS>\<Tab> ", [1,16])
  call cursor(3,1)
  call s:jump("dx\<CR>", [1,19])
  call cursor(3,1)
  call s:jump("wdxqq \<BS>\<BS>\<BS> ", [2,10])
  call cursor(3,1)
  call s:jump("W\<S-Tab>d ", [1,16])
  call cursor(3,1)
  call s:jump("wdxdi \<Esc>", [3,1])
  call s:jump(" \<Tab>wd\<C-C>", [3,1])
  call s:jump("wd\<C-U>DX\<CR>", [1,19])
  call cursor(3,1)
  call feedkeys("\<C-s>wdx ", 'xt')
  call assert_equal([1,16], [line('.'),col('.')])
  enew!
  call setline(1, ['退格修改', '银行', '重复', '长度', '音乐', '起点'])
  call cursor(6,1)
  call s:jump("lx \<Esc>", [6,1])
  call s:jump("hx \<Esc>", [6,1])
  call s:jump("gx ", [1,4])
  call s:jump("yh ", [2,1])
  call s:jump("cf ", [3,1])
  call s:jump("cd ", [4,1])
  call s:jump("yy ", [5,1])
  enew!
  call setline(1, ['人人人','Vim编辑','Vim 编辑','银行','行为','高系','测试'])
  call cursor(7,1)
  call s:jump("vIMbj ", [2,1])
  call s:jump("yh ", [4,1])
  call s:jump("xw ", [5,1])
  call s:jump("gx ", [6,1])
  call s:jump("rr\<Tab> ", [1,4])
  call s:jump("rr ", [1,1])
  call cursor(7,1)
  let marks = {'win':win_getid()}
  let state = {'query':'', 'frames':[], 'origin':square_dance#window#snapshot()}
  for k in ['r','r']
    call square_dance#search#append(state,k)
  endfor
  let frame = square_dance#search#frame(state)
  call assert_equal([[1,1,7],[1,4,10]],frame.hits)
  call square_dance#window#paint(marks,frame,0)
  redraw!
  call assert_equal(['人','人','人'],map([1,3,5],{_,c -> screenstring(1,c)}))
  call assert_equal(screenattr(1,1),screenattr(1,3))
  call assert_notequal(screenattr(1,1),screenattr(1,5))
  let current_attr = screenattr(1,1)
  let match_attr = screenattr(1,5)
  let mid = marks.SquareDanceMatch[0]
  let frame.index = 1
  call square_dance#window#paint(marks,frame,1)
  redraw!
  call assert_equal(match_attr, screenattr(1,1))
  call assert_equal(current_attr, screenattr(1,5))
  call assert_equal(mid,marks.SquareDanceMatch[0])
  call matchdelete(mid)
  call square_dance#window#clear(marks)
  call square_dance#window#clear(marks)
  call setline(2, '改变')
  call assert_false(square_dance#window#valid(state.origin))
  enew!
  call setline(1, [repeat('甲',29) . '稳定性','测试'])
  call cursor(2,1)
  set wrap
  call s:jump("wdx ", [1,88])
  call cursor(2,1)
  set nowrap
  call s:jump("wdx \<Esc>", [2,1])
  call cursor(1,94)
  normal! zs
  call s:jump("wdx \<Esc>", [1,94])
  enew!
  call setline(1, [repeat('a', 59) . '稳', '起'])
  call cursor(2,1)
  call s:jump("w \<Esc>", [2,1])
  enew!
  call setline(1, [repeat('甲', 120) . '稳定性起'])
  call cursor(1,370)
  normal! z$
  call s:jump("wdx ", [1,361])
  set wrap
  enew!
  call setline(1, ['稳定','稳定','稳定','测试'])
  call cursor(4,1)
  setlocal foldminlines=0
  3fold
  call cursor(4,1)
  call assert_equal(3,foldclosed(3))
  call s:jump("wd ", [2,1])
  normal! zE
  call cursor(4,1)
  if has('conceal')
    setlocal conceallevel=2
    let mid = matchaddpos('Conceal',[[3,1,3]])
    call s:jump("wd ", [2,1])
    call matchdelete(mid)
    call cursor(4,1)
    syntax match Hidden /稳/ conceal
    call s:jump("wd \<Esc>", [4,1])
    syntax clear
    setlocal conceallevel=0
  endif
  split
  let other = win_getid()
  wincmd w
  call cursor(4,1)
  let snapshot = getmatches(other)
  call s:jump("wd ", [3,1])
  call assert_equal(snapshot,getmatches(other))
  only
  enew!
  call setline(1, ['aXa','a a','a，a','a1a','a','a'])
  call cursor(1,2)
  call s:jump("a ", [1,3])
  call cursor(1,2)
  call s:jump("aa \<Esc>", [1,2])
  call s:jump("ax ", [1,1])
  call cursor(1,2)
  call s:jump("a\<Tab>\<BS>a\<S-Tab>\<Tab> ", [1,3])
  enew!
  set number relativenumber
  call setline(1, ['系统', repeat('甲',40), '折叠', '系统', '折叠', '起点', '系统', '下方系统', '系统'])
  3,5fold
  call cursor(6,1)
  redraw!
  call assert_equal('3', screenstring(1,3))
  call s:jump("xt3k", [1,1])
  call cursor(6,1)
  call s:jump("xt2j", [8,7])
  call cursor(6,1)
  call s:jump("xt1kj", [7,1])
  call cursor(6,1)
  call s:jump("xt3j", [9,1])
  normal! zE
  set nonumber norelativenumber
  enew!
  call setline(1, ['系统甲系统乙','当前系统','数据库'] + repeat(['空'], 8) + ['目标系统','系统'])
  call cursor(2,1)
  call s:jump("xt1k\<Tab> ", [1,10])
  call cursor(2,1)
  call s:jump("xt1ky ", [1,10])
  call cursor(2,1)
  call s:jump("xt1k\<BS>0j", [12,7])
  call cursor(2,1)
  call s:jump("xt1 \<Tab>1j", [13,1])
  call cursor(2,1)
  call s:jump("xt9j\<BS>0", [2,7])
  call cursor(2,1)
  call s:jump("xt1\<C-U>sjk1j", [3,1])
  call cursor(2,1)
  call s:jump("xt1\<Esc>", [2,1])
  call cursor(1,16)
  call s:jump("xt0 ", [1,1])
  call cursor(2,1)
  let state = {'query':'', 'frames':[], 'origin':square_dance#window#snapshot()}
  call square_dance#search#append(state, 'x')
  call square_dance#search#append(state, 't')
  call square_dance#search#locate(state, '1')
  call assert_equal([1,1,12,13], map(copy(square_dance#search#frame(state).hits), 'v:val[0]'))
  call square_dance#search#locate(state, '0')
  call assert_equal([[12,7,13]], square_dance#search#frame(state).hits)
  enew!
  call setline(1, repeat(['是啊是啊是啊是啊是啊是啊是啊是啊是啊是啊'], 15))
  let state = {'query':'', 'frames':[], 'origin':square_dance#window#snapshot()}
  call square_dance#search#append(state,'s')
  let frame = square_dance#search#frame(state)
  call assert_equal(149,len(frame.hits))
  let previous_matches = getmatches()
  call square_dance#window#paint(marks,frame,0)
  redraw!
  call assert_notequal(screenattr(15,37),screenattr(15,39))
  call square_dance#window#clear(marks)
  call assert_equal(previous_matches, getmatches())
  enew!
  set nowrapscan nowrap
  call setline(1, repeat(['空'], 140))
  call setline(25, '有数据库')
  call setline(65, '有数据库管理')
  call setline(68, '有数据库索引')
  call setline(120, '有数据库')
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-F> ", [25,4])
  call cursor(44,1)
  normal! zt
  call s:jump("sjk\<C-B> ", [25,4])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-N>\<C-N>gl ", [65,4])
  call s:jump("sjk\<C-N> ", [120,4])
  call s:jump("sjk\<C-P> ", [68,4])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-N>\<C-N>3j", [68,4])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-N>\<C-N>\<Tab> ", [68,4])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-N>\<C-N>\<C-U>sy ", [68,13])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-N>\<C-N>\<C-N>\<C-N>\<C-N> ", [120,4])
  set wrapscan
  call s:jump("sjk\<C-N> ", [25,4])
  call cursor(1,1)
  normal! zt
  call s:jump("sjk\<C-P> ", [120,4])
  call setline(49,repeat('甲',90))
  call cursor(49,190)
  normal! zt
  normal! zs
  redraw
  let initial = winsaveview()
  call s:jump("sjk\<C-N>\<C-P>\<C-F>\<C-B>\<Esc>", [49,190])
  call assert_equal(initial, winsaveview())
  call s:jump("\<C-B>sjk\<C-N>\<C-C>", [49,190])
  call assert_equal(initial, winsaveview())
  set wrap
  call cursor(1,1)
  normal! zt
  24,26fold
  call cursor(1,1)
  call s:jump("sjk\<C-N> ", [65,4])
  call assert_equal(24,foldclosed(25))
  normal! zE
  enew!
  call setline(1, repeat(['空'], 60))
  call setline(50, '人人人')
  call cursor(1,1)
  normal! zt
  call s:jump("rr\<C-N>\<C-N> ", [50,4])
  call cursor(1,1)
  normal! zt
  call s:jump("rr\<C-N>\<C-N>\<C-P> ", [50,1])
  call cursor(1,1)
  normal! zt
  call setline(46, '银行')
  call s:jump("yh\<C-N> ", [46,1])

catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
endtry
call writefile(empty(v:errors) ? ['OK'] : v:errors, $SD_RESULT)
qa!
