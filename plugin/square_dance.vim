if exists('g:loaded_square_dance')
  finish
endif
let g:loaded_square_dance = 1

nnoremap <silent> <Plug>(SquareDanceEnter) <Cmd>call square_dance#start()<CR>
if !hasmapto('<Plug>(SquareDanceEnter)', 'n') && empty(mapcheck('<C-s>', 'n'))
  nmap <silent> <C-s> <Plug>(SquareDanceEnter)
endif

function! s:highlights() abort
  highlight default link SquareDanceMatch IncSearch
  highlight default link SquareDanceCurrent Search
endfunction

call s:highlights()
augroup square_dance
  autocmd!
  autocmd ColorScheme * call <SID>highlights()
augroup END
