import vim
import re

def highlight_targets():
    # 获取用户输入的字符
    target_char = vim.eval('input("Enter target character: ")')
    
    # 匹配文档中所有目标字符
    matches = [(match.start(), match.group()) for match in re.finditer(target_char, vim.current.buffer[0])]
    
    # 检查匹配的结果是否为空
    if not matches:
        print("No matches found.")
        return
    
    # 计算光标位置
    cursor_pos = vim.current.window.cursor
    
    # 计算每个匹配项与光标位置的距离，并按距离排序
    sorted_matches = sorted(matches, key=lambda x: abs(x[0] - cursor_pos[1]))
    
    # 高亮显示匹配项
    for i, (match_pos, match_char) in enumerate(sorted_matches, start=1):
        # 在目标字符上方显示序号
        vim.current.buffer[0] += f"{i}{match_char}"
        # 高亮显示目标字符
        vim.current.buffer.add_highlight('Search', 0, match_pos, match_pos + 1)

def jump_to_target(target_index, direction):
    # 计算光标位置
    cursor_pos = vim.current.window.cursor
    
    # 获取匹配结果
    matches = [(match.start(), match.group()) for match in re.finditer(target_char, vim.current.buffer[0])]
    sorted_matches = sorted(matches, key=lambda x: abs(x[0] - cursor_pos[1]))
    
    # 根据方向调整目标索引
    if direction == 'k':
        target_index = -target_index
    
    # 确保目标索引在合理范围内
    target_index = min(max(target_index, 1), len(sorted_matches))
    
    # 跳转到目标字符
    vim.current.window.cursor = (1, sorted_matches[target_index - 1][0])

# 在Vim中定义自定义命令，用于高亮显示目标字符
vim.command('command! HighlightTargets :call highlight_targets()')

# 定义函数用于跳转到目标字符
vim.command('function! JumpToTarget(index, direction) | call jump_to_target(a:index, a:direction) | endfunction')

# 将函数绑定到键盘快捷键
vim.command('nnoremap <silent> <C-s> :call HighlightTargets()<CR>')
vim.command('nnoremap <silent> <C-1> :call JumpToTarget(1, "")<CR>')
vim.command('nnoremap <silent> <C-2> :call JumpToTarget(2, "")<CR>')
# 可以添加更多的快捷键映射，例如：<C-3>，<C-4>等

