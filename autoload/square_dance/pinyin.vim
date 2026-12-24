scriptencoding utf-8
let s:file = expand('<sfile>:p:h:h:h') . '/data/pinyin.json'

function! square_dance#pinyin#get() abort
  if exists('s:index')
    return s:index
  endif
  try
    let index = json_decode(join(readfile(s:file), "\n"))
    if type(index) != v:t_dict || len(index) != 8105
      throw 'expected 8105 characters'
    endif
    if !empty(filter(copy(index), 'strchars(v:key) != 1 || type(v:val) != v:t_string || v:val !~# ''\m^[a-z]\+$'''))
      throw 'invalid dictionary entry'
    endif
    let s:index = index
    return s:index
  catch
    throw 'square-dance: ' . s:file . ': ' . v:exception
  endtry
endfunction
