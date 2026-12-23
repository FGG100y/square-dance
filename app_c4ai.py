import re
import vim

def highlight_characters(char):
    """
    高亮显示文档中指定字符和以该字符为拼音首字母的汉字。

    Args:
        char (str): 要高亮显示的字符。
    """
    # 获取文档内容
    document = vim.current.buffer[:]

    # 正则表达式，匹配所有指定字符和以该字符为拼音首字母的汉字
    pattern = fr'[{char}][^a-zA-Z]*|[^a-zA-Z]*[{char}][^a-zA-Z]*'

    # 使用正则表达式在文档中搜索
    matches = [m.start() for m in re.finditer(pattern, document)]

    # 根据光标位置对匹配结果进行排序
    cursor_position = vim.current.window.cursor[0]
    sorted_matches = sorted(matches, key=lambda x: abs(x - cursor_position))

    # 高亮显示匹配的字符
    vim.current.window.matchadd('Search', pattern)

    # 显示目标字符序号和跳转功能
    for i, match_pos in enumerate(sorted_matches):
        if match_pos > cursor_position:
            # 光标之后的目标字符，显示序号和跳转功能
            vim.command(f'call setpos(".", [{match_pos}, 0, 0, 0])')
            vim.command(f'showcmd -- {"{i+1}<CR>"}')
        else:
            # 光标之前的目标字符，显示序号和跳转功能（需要按下 "k"）
            vim.command(f'call setpos(".", [{match_pos}, 0, 0, 0])')
            vim.command(f'showcmd -- {"{i+1}k<CR>"}')

# 注册快捷键
vim.command('nnoremap <C-s> :pyf ~/vim_plugin.py<CR>')

# 等待用户输入字符
char = input("请输入要搜索的字符：")

# 调用高亮显示函数
highlight_characters(char)
