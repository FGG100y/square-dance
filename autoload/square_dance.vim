scriptencoding utf-8
let s:save_cpo = &cpoptions
set cpoptions&vim
let s:active = 0

function! s:check() abort
  if v:version < 900 || has('nvim') || &encoding !=# 'utf-8'
    throw 'square-dance: 需要 Vim 9.0+ 和 UTF-8'
  endif
  if &l:rightleft
    throw 'square-dance: 不支持 rightleft 窗口'
  endif
  for name in ['getcharstr', 'screenpos', 'win_screenpos', 'win_getid', 'winsaveview',
        \ 'matchaddpos', 'matchdelete', 'getmatches', 'json_decode', 'getwininfo', 'win_id2tabwin', 'winrestview', 'searchpos']
    if !exists('*' . name)
      throw 'square-dance: 缺少 ' . name . '()'
    endif
  endfor
endfunction

function! s:prompt(state, frame, notice) abort
  let status = empty(a:frame) ? (empty(a:state.query) ? '输入首字母' : '无匹配，退格修改')
        \ : printf('%d/%d', a:frame.index + 1, len(a:frame.hits))
  if !empty(square_dance#search#digits(a:state)) && !empty(a:frame)
    let status = 'j下 k上 ' . status
  endif
  let room = max([1, &columns - 1 - (&ruler ? 18 : 0) - (&showcmd ? 11 : 0)])
  let note = a:notice . (a:state.origin.skipped ? ' 已跳过隐藏行' : '')
  let prompt = '简拼 ' . a:state.query . '_  ' . status
  if strdisplaywidth(prompt . note) <= room
    return prompt . note
  endif
  if strdisplaywidth(prompt) <= room
    return prompt
  endif
  if empty(a:frame)
    let status = empty(a:state.query) ? '' : '0'
  endif
  let tail = a:state.query . '_ ' . substitute(status, '^j下 k上 ', 'j/k ', '')
  return strpart(tail, max([0, strlen(tail) - room]))
endfunction

function! s:jump(state) abort
  let frame = square_dance#search#frame(a:state)
  let hit = frame.hits[frame.index]
  if !square_dance#window#visible(a:state.origin, hit)
    return '目标已不可见，已取消'
  endif
  call cursor(hit[0], hit[1])
  let a:state.committed = 1
  return ''
endfunction

function! s:run(state, marks) abort
  let notice = ''
  while 1
    let frame = square_dance#search#frame(a:state)
    redraw
    echo s:prompt(a:state, frame, notice)
    let key = getcharstr()
    let notice = ''
    if key ==# "\<Esc>" || key ==# "\<C-C>"
      return ''
    endif
    if !square_dance#window#valid(a:state.origin)
      return '窗口或文本已变化，已取消'
    endif
    let pending = !empty(square_dance#search#digits(a:state))
    if index(["\<C-F>", "\<C-B>", "\<C-N>", "\<C-P>"], key) >= 0
      let notice = square_dance#navigation#move(a:state, key)
    elseif key ==# "\<BS>" || key ==# "\<C-H>"
      call square_dance#search#backspace(a:state)
    elseif key ==# "\<C-U>"
      let a:state.query = ''
      let a:state.frames = []
      let a:state.origin.skipped = 0
    elseif key =~# '\m^[0-9]$' || (pending && (key ==# 'j' || key ==# 'k'))
      if !pending && (empty(frame) || a:state.query =~# '\d')
        let notice = empty(frame) ? ' 请先匹配简拼' : ' 已限定行，退格修改'
        continue
      endif
      let result = square_dance#search#locate(a:state, key)
      if result ==# 'jump'
        return s:jump(a:state)
      elseif result ==# 'missing'
        let notice = ' 该行无匹配'
        continue
      endif
    elseif pending
      let notice = ' 请按 j 或 k，退格修改'
      continue
    elseif key ==# ' ' || key ==# "\<CR>"
      if empty(frame)
        continue
      endif
      return s:jump(a:state)
    elseif key ==# "\<Tab>" || key ==# "\<S-Tab>"
      if !empty(frame) && len(frame.hits) > 1
        let n = len(frame.hits)
        let frame.index = (frame.index + n + (key ==# "\<Tab>" ? 1 : -1)) % n
        call square_dance#window#paint(a:marks, frame, 1)
      endif
      continue
    elseif key =~# '\m^[A-Za-z]$'
      call square_dance#search#append(a:state, tolower(key))
    else
      let notice = ' 请用英文字母输入简拼'
      continue
    endif
    let next = square_dance#search#frame(a:state)
    if !empty(frame) || !empty(next)
      call square_dance#window#paint(a:marks, next, 0)
    endif
  endwhile
endfunction

function! square_dance#start() abort
  if s:active
    return
  endif
  let s:active = 1
  let marks = {}
  let message = ''
  try
    call s:check()
    let origin = square_dance#window#snapshot()
    let marks.win = origin.win
    let state = {'origin': origin, 'query': '', 'frames': [], 'committed': 0}
    let message = s:run(state, marks)
  catch /^Vim:Interrupt$/
  catch
    let message = v:exception
  finally
    try
      try
        call square_dance#window#clear(marks)
      finally
        if exists('state') && !state.committed && square_dance#window#valid(state.origin)
          call winrestview(origin.view)
        endif
      endtry
    catch
      let message .= ' ' . v:exception
    finally
      let s:active = 0
      redraw
      echo ''
    endtry
  endtry
  if !empty(message)
    echohl WarningMsg
    try
      echomsg message
    finally
      echohl None
    endtry
  endif
endfunction

let &cpoptions = s:save_cpo
unlet s:save_cpo
