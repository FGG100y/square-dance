scriptencoding utf-8

function! s:compare(left, right) abort
  for i in range(5)
    let diff = a:left[i] - a:right[i]
    if diff
      return diff
    endif
  endfor
  return 0
endfunction

function! s:letter_matches(char, letter) abort
  if a:char =~# '\m^[a-zA-Z]$'
    return tolower(a:char) ==# a:letter
  endif
  return a:char =~# '\m^[㐀-䶿一-鿿𠀀-𲎯]$' && stridx(get(square_dance#pinyin#get(), a:char, ''), a:letter) >= 0
endfunction

function! s:first(origin, letter) abort
  let ranked = []
  for lnum in keys(a:origin.view.rows)
    let line = str2nr(lnum)
    let text = getline(line)
    if square_dance#window#safe(a:origin, line, text)
      let [offset, stop] = square_dance#window#span(a:origin, line, text)
      while offset < stop
        let [char, start, offset] = matchstrpos(text, '\m.', offset)
        if start < 0
          break
        endif
        let col = start + 1
        if [line, col] == a:origin.exclude || !s:letter_matches(char, a:letter)
          continue
        endif
        let pos = square_dance#window#position(a:origin, line, col)
        if empty(pos)
          continue
        endif
        let before = line < a:origin.cursor[0] || (line == a:origin.cursor[0] && col < a:origin.cursor[1])
        call add(ranked, [abs(pos.row - a:origin.row), abs(pos.col - a:origin.col), before, line, col, offset + 1])
      endwhile
    endif
  endfor
  return map(sort(ranked, function('s:compare')), 'v:val[3:]')
endfunction

function! s:extend(origin, previous, letter) abort
  let hits = []
  let selected = 0
  let current = a:previous.hits[a:previous.index]
  for hit in a:previous.hits
    let [line, start, end] = hit
    let char = matchstr(getline(line), '\m.', end - 1)
    if s:letter_matches(char, a:letter) && !empty(square_dance#window#position(a:origin, line, end))
      if hit is current
        let selected = len(hits)
      endif
      call add(hits, [line, start, end + strlen(char)])
    endif
  endfor
  return {'hits': hits, 'index': selected}
endfunction

function! square_dance#search#frame(state) abort
  return !empty(a:state.frames) && strlen(a:state.query) == len(a:state.frames) ? a:state.frames[-1] : {}
endfunction

function! square_dance#search#append(state, letter) abort
  let previous = square_dance#search#frame(a:state)
  let a:state.query .= a:letter
  if strlen(a:state.query) == 1
    let frame = {'hits': s:first(a:state.origin, a:letter), 'index': 0}
  elseif !empty(previous)
    let frame = s:extend(a:state.origin, previous, a:letter)
  else
    return
  endif
  if !empty(frame.hits)
    call add(a:state.frames, frame)
  endif
endfunction

function! square_dance#search#backspace(state) abort
  let a:state.query = strpart(a:state.query, 0, max([0, strlen(a:state.query) - 1]))
  if len(a:state.frames) > strlen(a:state.query)
    call remove(a:state.frames, -1)
  endif
endfunction

function! square_dance#search#digits(state) abort
  return matchstr(a:state.query, '\m[1-9][0-9]*$')
endfunction

function! square_dance#search#locate(state, key) abort
  let digits = square_dance#search#digits(a:state)
  let exact = a:key ==# 'j' || a:key ==# 'k' || (empty(digits) && a:key ==# '0')
  let frame = square_dance#search#frame(a:state)
  let hits = copy(get(frame, 'hits', []))
  let rows = a:state.origin.view.rows
  if exact
    let target = a:key ==# '0' ? '0' : (a:key ==# 'k' ? '-' : '') . digits
    call filter(hits, {_, hit -> string(rows[hit[0]]) ==# target})
  else
    let prefix = digits . a:key
    call filter(hits, {_, hit -> stridx(string(abs(rows[hit[0]])), prefix) == 0})
  endif
  if exact && empty(hits)
    return 'missing'
  endif
  if exact
    call sort(hits, {a,b -> a[1] - b[1]})
  endif
  let a:state.query .= a:key
  if !empty(hits)
    call add(a:state.frames, {'hits': hits, 'index': 0})
  endif
  return exact && len(hits) == 1 ? 'jump' : 'preview'
endfunction
