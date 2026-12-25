scriptencoding utf-8
let s:save_cpo = &cpoptions
set cpoptions&vim

function! s:relative_rows() abort
  let rows = {}
  let lnum = line('w0')
  let last = line('w$')
  let index = 0
  let here = 0
  while lnum <= last
    let end = has('folding') ? foldclosedend(lnum) : -1
    if end < 0
      let rows[lnum] = index
    endif
    if lnum <= line('.')
      let here = index
    endif
    let lnum = max([lnum, end]) + 1
    let index += 1
  endwhile
  return map(rows, 'v:val - here')
endfunction

function! s:view() abort
  let view = winsaveview()
  let view.rows = s:relative_rows()
  let view.size = [win_screenpos(0), winwidth(0), winheight(0), getwininfo(win_getid())[0].textoff]
  let view.bounds = [line('w0'), line('w$'), &l:wrap, &l:linebreak, &l:tabstop]
  if has('conceal')
    let view.conceal = [&l:conceallevel, &l:concealcursor]
  endif
  return view
endfunction

function! square_dance#window#snapshot() abort
  redraw
  let view = s:view()
  let [top, left] = view.size[0]
  let origin = {'win': win_getid(), 'buf': bufnr(), 'tick': b:changedtick, 'view': view,
        \ 'cursor': [line('.'), col('.')], 'row': top + winline() - 1, 'col': left + wincol() - 1,
        \ 'top': top, 'bottom': top + winheight(0) - 1, 'left': left + view.size[3],
        \ 'right': left + winwidth(0) - 1, 'skipped': 0}
  let origin.exclude = origin.cursor
  let origin.conceals = filter(getmatches(), 'v:val.group ==# "Conceal"')
  return origin
endfunction

function! square_dance#window#valid(origin) abort
  return win_getid() == a:origin.win && bufnr() == a:origin.buf && b:changedtick == a:origin.tick
        \ && s:view() == a:origin.view && filter(getmatches(), 'v:val.group ==# "Conceal"') == a:origin.conceals
endfunction

function! square_dance#window#safe(origin, lnum, text) abort
  if !has('conceal') || !&l:conceallevel || (a:lnum == line('.') && &l:concealcursor !~# 'n')
    return 1
  endif
  for item in a:origin.conceals
    if has_key(item, 'pattern')
      if a:text =~# item.pattern || item.pattern =~# '\V\\_\|\\n\|\\%'
        let a:origin.skipped = 1
        return 0
      endif
    else
      for key in keys(item)
        if key =~# '^pos\d' && item[key][0] == a:lnum
          let a:origin.skipped = 1
          return 0
        endif
      endfor
    endif
  endfor
  if exists('*synconcealed') && has('syntax_items')
    let offset = 0
    while offset < strlen(a:text)
      if synconcealed(a:lnum, offset + 1)[0]
        let a:origin.skipped = 1
        return 0
      endif
      let offset = matchend(a:text, '\m.', offset)
    endwhile
  endif
  return 1
endfunction

function! square_dance#window#span(origin, lnum, text) abort
  let size = strlen(a:text)
  let view = a:origin.view
  let width = a:origin.right - a:origin.left + 1
  if !exists('*virtcol2col') || !size
    return [0, size]
  endif
  if &l:wrap
    let skip = a:lnum == view.topline ? get(view, 'skipcol', 0) : 0
    let limit = skip + winheight(0) * winwidth(0)
  else
    let skip = view.leftcol
    let limit = skip + width
  endif
  let start = skip ? virtcol2col(a:origin.win, a:lnum, skip + 1) - 1 : 0
  let stop = size > limit || !&l:wrap ? virtcol2col(a:origin.win, a:lnum, limit) : size
  return [max([0, start]), stop]
endfunction

function! square_dance#window#position(origin, lnum, col) abort
  let p = screenpos(a:origin.win, a:lnum, a:col)
  if p.row < a:origin.top || p.row > a:origin.bottom || p.col < a:origin.left || p.endcol > a:origin.right
    return {}
  endif
  return p
endfunction

function! square_dance#window#visible(origin, hit) abort
  let [line, col, end] = a:hit
  let text = getline(line)
  if (has('folding') && foldclosed(line) >= 0) || !square_dance#window#safe(a:origin, line, text)
    return 0
  endif
  while col < end
    if empty(square_dance#window#position(a:origin, line, col))
      return 0
    endif
    let col = matchend(text, '\m.', col - 1) + 1
  endwhile
  return 1
endfunction

function! s:delete(marks, group) abort
  if !has_key(a:marks, a:group)
    return
  endif
  let ids = a:marks[a:group]
  if win_id2tabwin(a:marks.win)[0] != 0
    for match in getmatches(a:marks.win)
      if match.group ==# a:group && index(ids, match.id) >= 0
        call matchdelete(match.id, a:marks.win)
      endif
    endfor
  endif
  call remove(a:marks, a:group)
endfunction

function! square_dance#window#clear(marks) abort
  try
    call s:delete(a:marks, 'SquareDanceCurrent')
  finally
    call s:delete(a:marks, 'SquareDanceMatch')
  endtry
endfunction

function! s:add(marks, group, positions, priority) abort
  let a:marks[a:group] = []
  let size = has('patch-9.0.0620') ? len(a:positions) : 8
  for start in range(0, len(a:positions) - 1, size)
    let id = matchaddpos(a:group, a:positions[start : start + size - 1], a:priority)
    if id < 0
      throw 'square-dance: 无法添加高亮 ' . a:group
    endif
    call add(a:marks[a:group], id)
  endfor
endfunction

function! s:ranges(hits) abort
  let ranges = []
  for [line, start, end] in sort(copy(a:hits), {a,b -> a[0] == b[0] ? a[1]-b[1] : a[0]-b[0]})
    if !empty(ranges) && ranges[-1][0] == line && ranges[-1][1] + ranges[-1][2] >= start
      let ranges[-1][2] = max([ranges[-1][2], end - ranges[-1][1]])
    else
      call add(ranges, [line, start, end - start])
    endif
  endfor
  return ranges
endfunction

function! square_dance#window#paint(marks, frame, selection_only) abort
  if a:selection_only
    call s:delete(a:marks, 'SquareDanceCurrent')
  else
    call square_dance#window#clear(a:marks)
    if empty(a:frame)
      return
    endif
    call s:add(a:marks, 'SquareDanceMatch', s:ranges(a:frame.hits), 10)
  endif
  let [line, start, end] = a:frame.hits[a:frame.index]
  call s:add(a:marks, 'SquareDanceCurrent', [[line, start, end - start]], 11)
endfunction

let &cpoptions = s:save_cpo
unlet s:save_cpo
