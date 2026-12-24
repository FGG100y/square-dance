scriptencoding utf-8
let s:classes = {}

function! s:pattern(query) abort
  let classes = []
  for letter in split(a:query, '\zs')
    if !has_key(s:classes, letter)
      let chars = filter(copy(square_dance#pinyin#get()), 'stridx(v:val, letter) >= 0')
      let s:classes[letter] = '[' . letter . toupper(letter) . join(keys(chars), '') . ']'
    endif
    call add(classes, s:classes[letter])
  endfor
  " End the reported match after one character so 'cpo-c' cannot skip overlapping starts.
  return '\%#=2\m\C' . classes[0] . '\ze' . join(classes[1:], '')
endfunction

function! s:rebuild(state, query) abort
  let origin = square_dance#window#snapshot()
  let origin.exclude = a:state.origin.exclude
  let page = {'origin': origin, 'query': '', 'frames': []}
  for letter in split(a:query, '\zs')
    call square_dance#search#append(page, letter)
  endfor
  return page
endfunction

function! s:select(page, pos) abort
  let frame = square_dance#search#frame(a:page)
  if !empty(frame)
    for i in range(len(frame.hits))
      if frame.hits[i][:1] == a:pos
        let frame.index = i
        return 1
      endif
    endfor
  endif
  return 0
endfunction

function! s:skip(exclude) abort
  return [line('.'), col('.')] == a:exclude || (has('folding') && foldclosed(line('.')) >= 0)
endfunction

function! s:find(state, query, forward) abort
  let frame = square_dance#search#frame(a:state)
  let anchor = empty(frame) ? a:state.origin.cursor : frame.hits[frame.index][:1]
  let pattern = s:pattern(a:query)
  let flags = a:forward ? 'n' : 'nb'
  let seen = {}
  let keep = 0
  let view = winsaveview()
  try
    call cursor(anchor)
    while 1
      let pos = searchpos(pattern, flags, 0, 0, function('s:skip', [a:state.origin.exclude]))
      if pos[0] <= 0 || pos == anchor || has_key(seen, string(pos))
        return ' 该方向无其他匹配'
      endif
      if a:query ==# a:state.query && s:select(a:state, pos)
        return ''
      endif
      let seen[string(pos)] = 1
      call cursor(pos)
      let page = s:rebuild(a:state, a:query)
      if s:select(page, pos)
        call extend(a:state, page)
        let keep = 1
        return ''
      endif
    endwhile
  finally
    if !keep
      call winrestview(view)
    endif
  endtry
endfunction

function! square_dance#navigation#move(state, key) abort
  let query = substitute(a:state.query, '\m[1-9][0-9]*[jk]\?\|0', '', '')
  if a:key ==# "\<C-F>" || a:key ==# "\<C-B>"
    execute "silent keepjumps normal! " . a:key
    call extend(a:state, s:rebuild(a:state, query))
    return ''
  endif
  if empty(query)
    return ' 请先输入简拼'
  endif
  return s:find(a:state, query, a:key ==# "\<C-N>")
endfunction
