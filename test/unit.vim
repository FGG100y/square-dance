set encoding=utf-8
set runtimepath^=.
try
  runtime plugin/square_dance.vim
  call assert_equal(synIDtrans(hlID('IncSearch')), synIDtrans(hlID('SquareDanceMatch')))
  call assert_equal(synIDtrans(hlID('Search')), synIDtrans(hlID('SquareDanceCurrent')))
  call assert_equal('<Plug>(SquareDanceEnter)', maparg('<C-s>', 'n'))
  let temp = tempname()
  call mkdir(temp . '/autoload/square_dance', 'p')
  call mkdir(temp . '/data')
  let loader = temp . '/autoload/square_dance/pinyin.vim'
  call writefile(readfile('autoload/square_dance/pinyin.vim'), loader)
  let &runtimepath = temp . ',' . &runtimepath
  try
    call square_dance#pinyin#get()
    call assert_report('Expected missing dictionary error')
  catch /^square-dance:/
    call assert_match('pinyin.json', v:exception)
  endtry
  call writefile(readfile('data/pinyin.json'), temp . '/data/pinyin.json')
  let dict = square_dance#pinyin#get()
  call delete(temp, 'rf')
  call assert_equal(8105, len(dict))
  for [char, expected] in items({'格':'g', '行':'hx', '重':'cz', '长':'cz', '乐':'ly', '校':'jx'})
    call assert_equal(expected, dict[char], char)
  endfor
  call assert_equal('w', dict['稳'])
  let state = {'query': 'abc', 'frames': [{'index': 0}]}
  call assert_equal({}, square_dance#search#frame(state))
  call square_dance#search#backspace(state)
  call assert_equal({}, square_dance#search#frame(state))
  call square_dance#search#backspace(state)
  call assert_equal({'index': 0}, square_dance#search#frame(state))
  call square_dance#search#backspace(state)
  call assert_equal([], state.frames)
catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
endtry
call writefile(empty(v:errors) ? ['OK'] : v:errors, $SD_RESULT)
qa!
